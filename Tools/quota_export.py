"""Export only quota windows from a local Codex or Antigravity session."""
import argparse
from contextlib import contextmanager
from datetime import datetime, timezone, timedelta
import json
import math
import os
from pathlib import Path
import queue
import shutil
import subprocess
import sys
import tempfile
import threading
import time


def timestamp(date):
    return date.astimezone(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def numeric(value):
    return type(value) in (float, int) and math.isfinite(value)


def codex_rows(result):
    buckets = result.get("rateLimitsByLimitId") or {}
    if not buckets and result.get("rateLimits"):
        single = result["rateLimits"]
        buckets = {single.get("limitId") or "codex": single}
    rows = []
    for key, bucket in buckets.items():
        for kind in ("primary", "secondary"):
            window = bucket.get(kind)
            if not window:
                continue
            used = window.get("usedPercent")
            if not numeric(used) or not 0 <= used <= 100:
                continue
            minutes = window.get("windowDurationMins")
            name = f"{key} · {kind}"
            if numeric(minutes) and minutes > 0:
                length = f"{minutes / 60:g}h" if minutes % 60 == 0 else f"{minutes:g}m"
                name += f" · {length}"
            row = dict(platform="Codex", window=name, usedPercent=used)
            reset = window.get("resetsAt")
            if numeric(reset):
                row["resetsAt"] = timestamp(datetime.fromtimestamp(reset, timezone.utc))
            rows.append(row)
    return rows


def antigravity_rows(payload, now):
    buckets = payload.get("quota")
    if not isinstance(buckets, dict):
        raise ValueError("No quota object in status-line input. Check your Antigravity CLI version.")
    rows = []
    for name, status in buckets.items():
        if not isinstance(status, dict) or status.get("disabled"):
            continue
        fraction, amount = status.get("remaining_fraction"), status.get("remaining_amount")
        row = dict(platform="Antigravity", window=name)
        if numeric(fraction) and 0 <= fraction <= 1:
            row["usedPercent"] = round((1 - fraction) * 100, 4)
        elif numeric(amount) and amount >= 0:
            row["remainingAmount"] = amount
        else:
            continue
        reset = status.get("reset_time")
        if isinstance(reset, str):
            parsed = datetime.fromisoformat(reset.replace("Z", "+00:00"))
            if parsed.tzinfo is not None:
                row["resetsAt"] = timestamp(parsed)
        elif numeric(status.get("reset_in_seconds")):
            row["resetsAt"] = timestamp(now + timedelta(seconds=status["reset_in_seconds"]))
        rows.append(row)
    return rows


def claude_rows(payload):
    windows = payload.get("rate_limits")
    if not isinstance(windows, dict):
        raise ValueError("Claude Code has not supplied account rate limits yet.")
    rows = []
    for key, label in (("five_hour", "5h"), ("seven_day", "7d"), ("spend_limit", "Spend limit")):
        window = windows.get(key)
        if not isinstance(window, dict):
            continue
        used = window.get("used_percentage")
        if not numeric(used) or not 0 <= used <= 100:
            continue
        row = dict(platform="Claude Code", window=label, usedPercent=used)
        if numeric(window.get("resets_at")):
            row["resetsAt"] = timestamp(datetime.fromtimestamp(window["resets_at"], timezone.utc))
        rows.append(row)
    return rows


def local_snapshot():
    base = Path(os.environ["LOCALAPPDATA"]) if os.name == "nt" else Path.home() / ".local" / "share"
    return base / "DuoQuota" / "quota.json"


def read_codex(executable, *, publish=None, stop=None, interval=30):
    binary = shutil.which(executable)
    if not binary:
        raise ValueError("Cannot find Codex. Install the CLI and sign in on this computer.")
    with subprocess.Popen([binary, "app-server"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                          text=True, encoding="utf-8") as process:
        inbox = queue.Queue()

        def read_stdout():
            try:
                for line in process.stdout:
                    inbox.put(line)
            finally:
                inbox.put(None)

        threading.Thread(target=read_stdout, daemon=True).start()

        def send(message):
            process.stdin.write(json.dumps(message) + "\n")
            process.stdin.flush()

        def wait_for(message_id):
            deadline = time.monotonic() + 20
            while time.monotonic() < deadline:
                if stop is not None and stop.is_set():
                    raise RuntimeError("Collector stopped.")
                try:
                    line = inbox.get(timeout=min(1, max(.001, deadline - time.monotonic())))
                except queue.Empty:
                    continue
                if line is None:
                    raise RuntimeError("Codex app-server closed before returning quota data.")
                reply = json.loads(line)
                if reply.get("id") != message_id or "method" in reply:
                    continue
                if "error" in reply:
                    raise RuntimeError("Codex rejected the read request. Check CLI login and version.")
                return reply["result"]
            raise TimeoutError("Codex app-server did not respond within 20 seconds.")

        try:
            send(dict(id=1, method="initialize", params=dict(clientInfo=dict(
                name="duo_quota", title="Duo Widget Studio", version="1.0"))))
            wait_for(1)
            send(dict(method="initialized", params={}))
            request_id = 2
            while stop is None or not stop.is_set():
                send(dict(id=request_id, method="account/rateLimits/read", params={}))
                result = wait_for(request_id)
                if publish is None:
                    return result
                publish(result)
                deadline = time.monotonic() + interval
                while not stop.is_set() and time.monotonic() < deadline:
                    try:
                        line = inbox.get(timeout=min(1, max(.001, deadline - time.monotonic())))
                    except queue.Empty:
                        continue
                    if line is None:
                        raise RuntimeError("Codex disconnected.")
                    if json.loads(line).get("method") == "account/rateLimits/updated":
                        break
                request_id += 1
        finally:
            process.terminate()
            try:
                process.wait(timeout=3)
            except subprocess.TimeoutExpired:
                process.kill()


@contextmanager
def file_lock(path):
    # A permanent sidecar avoids a lock-inode race between independent CLI hooks.
    with Path(str(path) + ".lock").open("a+b") as lock:
        if os.name == "nt":
            import msvcrt
            if lock.tell() == 0:
                lock.write(b"\0")
                lock.flush()
            lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_LOCK, 1)
        else:
            import fcntl
            fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            yield
        finally:
            if os.name == "nt":
                lock.seek(0)
                msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                fcntl.flock(lock, fcntl.LOCK_UN)


def write_snapshot(path, platform, rows, now):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with file_lock(path):
        previous = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {"quotas": []}
        # Preserve each platform's measured time when another provider refreshes.
        other = [dict(row, measuredAt=row.get("measuredAt") or previous["updatedAt"])
                 for row in previous["quotas"] if row["platform"] != platform]
        current = [dict(row, measuredAt=timestamp(now)) for row in rows]
        merged = sorted(other + current, key=lambda row: (row["platform"], row["window"]))
        data = {"updatedAt": timestamp(now), "quotas": merged}
        fd, name = tempfile.mkstemp(prefix=".duo-", dir=path.parent)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                json.dump(data, handle, ensure_ascii=False, indent=2)
                handle.write("\n")
            os.replace(name, path)
        finally:
            Path(name).unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=["codex", "antigravity", "claude"])
    parser.add_argument("--out", default=local_snapshot(), type=Path)
    parser.add_argument("--codex", default="codex", help="Path to the local Codex CLI")
    args = parser.parse_args()
    if args.platform == "codex":
        rows = codex_rows(read_codex(args.codex))
        platform = "Codex"
    else:
        data = sys.stdin.buffer.read(1_000_001)
        if len(data) > 1_000_000:
            raise ValueError("Status line payload is too large.")
        payload = json.loads(data)
        if args.platform == "antigravity":
            rows = antigravity_rows(payload, datetime.now(timezone.utc))
            platform = "Antigravity"
        else:
            rows = claude_rows(payload)
            platform = "Claude Code"
    write_snapshot(args.out, platform, rows, datetime.now(timezone.utc))
    print(f"Duo · {platform} · {len(rows)} windows")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, KeyError) as exc:
        sys.exit(str(exc))
