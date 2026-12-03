#!/usr/bin/env python3
"""
KIWI Real AI Quota Bridge & Secure Non-LAN Cloud Relay (macOS / Windows / Linux)
================================================================================
Zero-Argument Default Behavior:
  Running `python3 Scripts/kiwi_quota_bridge.py` with NO arguments automatically:
    1. Detects whether the official Google Antigravity CLI (`agy`) is installed;
       if missing, installs it automatically via the official OS installer
       (pass `--skip-install` to skip, or `--install-only` to install and exit;
       `--auto-install-agy` is kept as a backward-compatible alias).
    2. Reads REAL local AI CLI credentials & live quota endpoints:
         - Claude Code (`~/.claude/.credentials.json` or macOS Keychain -> api.anthropic.com/api/oauth/usage)
         - OpenAI Codex (`~/.codex/auth.json` with OAuth auto-refresh -> chatgpt.com/backend-api/wham/usage,
           mapped strictly by each window's `limit_window_seconds` + `reset_after_seconds`,
           preserving non-standard windows in `quotaWindows`)
         - Google Antigravity (auto-detects Windows / macOS / Linux):
             * Priority 1: Antigravity CLI (`agy -p /usage --output-format json`)
               (first-time setup still requires running `agy` once for Google OAuth login).
             * Priority 2: Running Antigravity Desktop App local Language Server
               (`RetrieveUserQuotaSummary` / `GetUserStatus` with single-model-group selection
               and disabled-bucket filtering).
             * Priority 3: Local CLI StatusLine quota snapshot JSON or local OAuth token
               against Google Cloud Code quota APIs.
             * Priority 4: Upstream unavailable -> reports `quotaStatus: "unknown"` with
               event-timestamp-filtered local activity counts (never fabricates quota %).
    3. Starts the threaded local LAN bridge (`0.0.0.0:8765`, auto-generated Bearer token,
       read-only by default) — or enters True Zero-Port Push-Only Mode when Gist/Worker
       relay is configured without `--serve-http` / `--host` / `--port` / `--enable-write`.

Security & Reliability Guarantees:
  - True Zero-Port Push-Only Mode: when `--gist-id`+`--gist-token` or `--push-url`
    is configured without `--serve-http` / `--host` / `--port` / `--enable-write`,
    NO local HTTP port is opened (zero port conflicts on 8765).
  - Cloud Snapshot Protection: if all platforms fail or have unknown quota, cloud
    pushes are skipped so the last good Gist/Worker snapshot is never overwritten;
    local HTTP serves the last valid cached snapshot with its original `sampledAt`
    (or HTTP 503 on cold-start failure).
  - Non-loopback HTTP bindings (`0.0.0.0`) ALWAYS require Bearer authentication
    (auto-generated pairing token if `--auth-token` is omitted), and `POST /api/v1/quota`
    is read-only (HTTP 403) unless `--enable-write` is explicitly specified.
  - Headless CLI protection (`NO_BROWSER=1`, `BROWSER=false`, 10m auth cooldown)
    prevents background polling from spamming browser login popups.

Usage Modes:
  A) Zero-Argument Quick Start (Auto-installs `agy` CLI + Starts LAN Bridge):
       python3 Scripts/kiwi_quota_bridge.py

  B) Zero-Port Private GitHub Gist Sync (Recommended for 5G — Zero Open Ports!):
       python3 Scripts/kiwi_quota_bridge.py \
         --gist-id <YOUR_PRIVATE_GIST_ID> \
         --gist-token <GIST_ONLY_PAT> \
         --e2e-key <YOUR_PASSPHRASE> \
         --interval 180
     (Also supports env vars: KIWI_GIST_ID, KIWI_GIST_TOKEN, KIWI_E2E_KEY, KIWI_AUTH_TOKEN, KIWI_PUSH_URL)
     Add `--serve-http` if you also want the local LAN HTTP server enabled.
     Then in KIWI on iPhone -> Remote URL: gist://<YOUR_PRIVATE_GIST_ID>

  C) Authenticated HTTPS Tunnel (Cloudflare Tunnel / Tailscale):
       python3 Scripts/kiwi_quota_bridge.py \
         --host 127.0.0.1 \
         --port 8765 \
         --auth-token <RANDOM_BEARER_SECRET> \
         --e2e-key <YOUR_PASSPHRASE>
       cloudflared tunnel --url http://127.0.0.1:8765
"""

from __future__ import annotations

import argparse
import base64
import glob
import hashlib
import hmac
import json
import os
import platform
import re
import secrets
import shutil
import socket
import ssl
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

STATE_OVERRIDE_PATH = Path(__file__).with_name("kiwi_quota_state.json")
LOOPBACK_HOSTS = {"127.0.0.1", "localhost", "::1"}
USER_AGENT = "KIWI-Quota-Bridge/2.5"

AGY_INSTALL_SH_URL = "https://antigravity.google/cli/install.sh"
AGY_INSTALL_PS1_URL = "https://antigravity.google/cli/install.ps1"
AGY_SNAPSHOT_MAX_AGE_SEC = 1800

CODEX_OAUTH_CLIENT_ID = "app_EMoamEEZ73f0CkXaXp7hrann"
_CODEX_REFRESH_LOCK = threading.Lock()
_STATE_WRITE_LOCK = threading.Lock()
_LAST_VALID_LOCK = threading.Lock()
_LAST_VALID_RAW_SNAPSHOT: dict[str, Any] | None = None
_AGY_CLI_AUTH_COOLDOWN_UNTIL = 0.0

_ISO_FRAC_RE = re.compile(r"\.(\d+)")


# ==============================================================================
# Core HTTP, Parsing, Security & Atomic File Helpers
# ==============================================================================

def _http_json(
    method: str,
    url: str,
    headers: dict[str, str],
    payload: dict[str, Any] | None = None,
    timeout: float = 8.0,
    insecure_tls: bool = False,
) -> tuple[int, dict[str, Any] | None]:
    body = json.dumps(payload, ensure_ascii=False).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(url, data=body, method=method)
    for k, v in headers.items():
        req.add_header(k, v)
    if body is not None:
        req.add_header("Content-Type", "application/json; charset=utf-8")
    ctx = ssl._create_unverified_context() if (insecure_tls and url.startswith("https://")) else None
    try:
        with urllib.request.urlopen(req, timeout=timeout, context=ctx) as resp:
            raw = resp.read().decode("utf-8")
            return resp.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as exc:
        return exc.code, None
    except Exception:
        return 0, None


def _opt_float(val: Any) -> float | None:
    if val is None or isinstance(val, bool):
        return None
    try:
        num = float(val)
        if num != num:  # NaN guard
            return None
        return num
    except (TypeError, ValueError):
        return None


def _iso_to_epoch(iso_str: str | None) -> int | None:
    if not iso_str or not isinstance(iso_str, str):
        return None
    s = iso_str.strip()
    if not s:
        return None
    if s.endswith(("Z", "z")):
        s = s[:-1] + "+00:00"
    # Python 3.9/3.10 `fromisoformat` only accepts 3 or 6 fractional digits; normalize any length (1..9+) to 6.
    s = _ISO_FRAC_RE.sub(lambda m: "." + m.group(1)[:6].ljust(6, "0"), s, count=1)
    try:
        dt = datetime.fromisoformat(s)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        ts = int(dt.timestamp())
        return ts if ts > 0 else None
    except Exception:
        return None


def _positive_epoch(val: Any) -> int | None:
    parsed = _opt_float(val)
    if parsed is None and isinstance(val, str):
        iso_ts = _iso_to_epoch(val)
        if iso_ts is not None and iso_ts > 0:
            return iso_ts
        return None
    if parsed is None or parsed <= 0:
        return None
    return int(parsed)


def _atomic_write_text(path: Path, content: str, mode: int | None = None) -> None:
    tmp_name = f".{path.name}.{os.getpid()}.{secrets.token_hex(4)}.tmp"
    tmp_path = path.with_name(tmp_name)
    try:
        if mode is not None and os.name != "nt":
            fd = os.open(str(tmp_path), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, mode)
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                fh.write(content)
        else:
            tmp_path.write_text(content, encoding="utf-8")
            if mode is not None:
                try:
                    os.chmod(tmp_path, mode)
                except OSError:
                    pass
        tmp_path.replace(path)
    except Exception:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def _read_macos_keychain_secret(service: str, account: str | None = None, timeout: float = 2.0) -> str:
    if sys.platform != "darwin":
        return ""
    sec_bin = shutil.which("security")
    if not sec_bin:
        return ""
    cmd = [sec_bin, "find-generic-password", "-s", service]
    if account:
        cmd.extend(["-a", account])
    cmd.append("-w")
    try:
        proc = subprocess.run(
            cmd,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=timeout,
        )
        if proc.returncode == 0:
            return (proc.stdout or "").strip()
    except Exception:
        pass
    return ""


def _clean_gist_id(raw_id: str) -> str:
    s = raw_id.strip()
    if s.lower().startswith("gist://"):
        s = s[len("gist://"):]
    s = s.split("#", 1)[0].split("?", 1)[0].strip("/")
    parts = [p for p in s.split("/") if p and p != "gists"]
    last = parts[-1] if parts else ""
    if last.endswith(".git"):
        last = last[:-4]
    return last


def _clean_bearer_token(raw_token: str) -> str:
    s = raw_token.strip().strip('"').strip("'").strip()
    if s.lower().startswith("bearer "):
        s = s[7:].strip()
    elif s.lower().startswith("token "):
        s = s[6:].strip()
    return "".join(s.split())


def _hkdf_sha256(ikm: bytes, salt: bytes, info: bytes, length: int = 32) -> bytes:
    """RFC 5869 HKDF-SHA256 (stdlib only, matches Swift CryptoKit HKDF<SHA256> byte-for-byte)."""
    prk = hmac.new(salt, ikm, hashlib.sha256).digest()
    okm = b""
    t = b""
    counter = 1
    while len(okm) < length:
        t = hmac.new(prk, t + info + bytes([counter]), hashlib.sha256).digest()
        okm += t
        counter += 1
    return okm[:length]


def encrypt_envelope(payload_dict: dict[str, Any], passphrase: str) -> dict[str, Any]:
    """Encrypts payload with AES-256-GCM + HKDF-SHA256 matching KIWI iOS CryptoKit."""
    try:
        from cryptography.hazmat.primitives.ciphers.aead import AESGCM  # type: ignore
    except ImportError as exc:
        raise RuntimeError(
            "E2E encryption requires `cryptography`: run `pip install cryptography`, "
            "or omit --e2e-key to rely on HTTPS TLS + Bearer Token auth."
        ) from exc

    plaintext = json.dumps(payload_dict, ensure_ascii=False).encode("utf-8")
    salt = secrets.token_bytes(16)
    nonce = secrets.token_bytes(12)
    key = _hkdf_sha256(passphrase.encode("utf-8"), salt, b"KIWI-QUOTA-E2E-V1", 32)
    ct_and_tag = AESGCM(key).encrypt(nonce, plaintext, None)
    ciphertext, tag = ct_and_tag[:-16], ct_and_tag[-16:]
    return {
        "encrypted": True,
        "alg": "AES-256-GCM",
        "salt": base64.b64encode(salt).decode("ascii"),
        "nonce": base64.b64encode(nonce).decode("ascii"),
        "ciphertext": base64.b64encode(ciphertext).decode("ascii"),
        "tag": base64.b64encode(tag).decode("ascii"),
    }


def resolve_runtime_security(host: str, auth_token: str, enable_write: bool) -> tuple[str, bool, bool]:
    """Enforces Bearer authentication on non-loopback bindings and read-only default."""
    is_loopback = host in LOOPBACK_HOSTS
    effective_token = _clean_bearer_token(auth_token)
    auto_generated = False
    if not is_loopback and not effective_token:
        effective_token = secrets.token_urlsafe(24)
        auto_generated = True
    return effective_token, auto_generated, bool(enable_write)


# ==============================================================================
# Antigravity CLI (`agy`) Auto-Detection & Zero-Arg Default Installation
# ==============================================================================

def _prepend_to_path(directory: str) -> None:
    current = os.environ.get("PATH", "")
    entries = current.split(os.pathsep) if current else []
    if directory not in entries:
        os.environ["PATH"] = f"{directory}{os.pathsep}{current}" if current else directory


def find_antigravity_cli() -> str | None:
    """Locates the official Google Antigravity CLI (`agy`) binary across PATH and standard install dirs."""
    is_win = sys.platform == "win32" or platform.system() == "Windows"
    candidates_in_path = ("agy.cmd", "agy.exe", "agy") if is_win else ("agy",)
    for name in candidates_in_path:
        found = shutil.which(name)
        if found:
            return found

    home = Path.home()
    if is_win:
        local_app_data = Path(os.environ.get("LOCALAPPDATA", str(home / "AppData" / "Local")))
        default_paths = [
            local_app_data / "agy" / "bin" / "agy.exe",
            local_app_data / "agy" / "bin" / "agy.cmd",
            home / "AppData" / "Local" / "agy" / "bin" / "agy.exe",
            home / ".local" / "bin" / "agy.exe",
            home / ".antigravity" / "bin" / "agy.exe",
        ]
    else:
        default_paths = [
            home / ".local" / "bin" / "agy",
            Path("/opt/homebrew/bin/agy"),
            Path("/usr/local/bin/agy"),
            home / ".antigravity" / "bin" / "agy",
            home / ".gemini" / "antigravity-cli" / "bin" / "agy",
        ]

    for cand in default_paths:
        try:
            if cand.is_file() and (is_win or os.access(cand, os.X_OK)):
                _prepend_to_path(str(cand.parent))
                return str(cand)
        except OSError:
            continue
    return None


# Backward-compatible alias used by commit 2d9d0aba
_find_agy_cli = find_antigravity_cli


def get_antigravity_cli_version(agy_bin: str) -> str:
    try:
        proc = subprocess.run(
            [agy_bin, "--version"],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=5,
        )
        output = (proc.stdout or "") + "\n" + (proc.stderr or "")
        for line in output.splitlines():
            stripped = line.strip()
            if stripped:
                return stripped
    except Exception:
        pass
    return ""


def _download_installer_script(url: str, dest: Path) -> bool:
    curl_bin = shutil.which("curl")
    if curl_bin:
        try:
            proc = subprocess.run(
                [curl_bin, "-fsSL", url, "-o", str(dest)],
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                timeout=30,
            )
            if proc.returncode == 0 and dest.is_file() and dest.stat().st_size > 0:
                return True
        except Exception:
            pass

    try:
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(req, timeout=30) as resp:
            data = resp.read()
        if data:
            dest.write_bytes(data)
            return True
    except Exception as exc:
        print(f"[KIWI Setup] 下载 Antigravity CLI 安装脚本失败 ({url}): {exc}", file=sys.stderr)
    return False


def install_antigravity_cli() -> bool:
    """Installs the official Google Antigravity CLI (`agy`) for macOS / Linux / Windows."""
    try:
        is_win = sys.platform == "win32" or platform.system() == "Windows"
        if is_win:
            ps_bin = shutil.which("pwsh") or shutil.which("powershell")
            if not ps_bin:
                print("[KIWI Setup] 未找到 PowerShell，无法自动安装 Antigravity CLI (agy)。", file=sys.stderr)
                return False
            with tempfile.TemporaryDirectory(prefix="kiwi_agy_install_") as tmp_dir:
                script_path = Path(tmp_dir) / "install.ps1"
                if _download_installer_script(AGY_INSTALL_PS1_URL, script_path):
                    cmd = [ps_bin, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(script_path)]
                else:
                    cmd = [ps_bin, "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", f"irm {AGY_INSTALL_PS1_URL} | iex"]
                proc = subprocess.run(cmd, timeout=180)
                if proc.returncode != 0:
                    print(f"[KIWI Setup] 安装脚本退出码非 0 (exit code {proc.returncode})。", file=sys.stderr)
                return proc.returncode == 0

        bash_bin = shutil.which("bash")
        if not bash_bin:
            print("[KIWI Setup] 未找到 bash，无法自动安装 Antigravity CLI (agy)。", file=sys.stderr)
            return False

        with tempfile.TemporaryDirectory(prefix="kiwi_agy_install_") as tmp_dir:
            script_path = Path(tmp_dir) / "install.sh"
            if not _download_installer_script(AGY_INSTALL_SH_URL, script_path):
                return False
            proc = subprocess.run([bash_bin, str(script_path)], timeout=180)
            if proc.returncode != 0:
                print(f"[KIWI Setup] 安装脚本退出码非 0 (exit code {proc.returncode})。", file=sys.stderr)
            return proc.returncode == 0
    except (OSError, subprocess.SubprocessError, urllib.error.URLError, TimeoutError) as exc:
        print(f"[KIWI Setup] 安装 Antigravity CLI (agy) 时发生异常: {exc}", file=sys.stderr)
        return False


def ensure_antigravity_cli_installed(
    auto_install: bool = True,
    force_reinstall: bool = False,
) -> str | None:
    """Ensures the official Antigravity CLI (`agy`) is installed; installs by default when absent."""
    if not force_reinstall:
        existing = find_antigravity_cli()
        if existing:
            ver = get_antigravity_cli_version(existing)
            suffix = f" ({ver})" if ver else ""
            print(f"[KIWI Setup] Antigravity CLI (agy) 已就绪: {existing}{suffix}")
            return existing

    if not auto_install:
        print("[KIWI Setup] 未检测到 Antigravity CLI (agy)（已通过 --skip-install 跳过自动安装）")
        return None

    os_name = platform.system()
    if force_reinstall:
        print(f"[KIWI Setup] 正在 {os_name} 上安装/更新官方 Antigravity CLI 客户端 (agy)...")
    else:
        print(f"[KIWI Setup] 未检测到 Antigravity CLI (agy)，正在 {os_name} 上自动安装官方客户端...")

    ok = install_antigravity_cli()
    installed = find_antigravity_cli()
    if ok and installed:
        ver = get_antigravity_cli_version(installed)
        suffix = f" ({ver})" if ver else ""
        print(f"[KIWI Setup] Antigravity CLI (agy) 安装成功: {installed}{suffix}")
        print("[KIWI Setup] 提示: 若尚未登录，请在新终端运行 `agy` 完成一次 Google 账号授权。")
        return installed

    is_win = sys.platform == "win32" or os_name == "Windows"
    manual_cmd = (
        f"irm {AGY_INSTALL_PS1_URL} | iex"
        if is_win
        else f"curl -fsSL {AGY_INSTALL_SH_URL} | bash"
    )
    print(
        f"[KIWI Setup] 警告: Antigravity CLI (agy) 自动安装未完成（将继续以降级模式启动配额桥接）。\n"
        f"             您可手动执行安装命令: {manual_cmd}",
        file=sys.stderr,
    )
    return installed


def ensure_agy_cli_installed() -> bool:
    """Backward-compatible wrapper returning True when `agy` is available after ensuring installation."""
    return ensure_antigravity_cli_installed(auto_install=True, force_reinstall=False) is not None


# ==============================================================================
# Provider 1: Claude Code Quota
# ==============================================================================

def _extract_claude_access_token(raw_text: str) -> str:
    if not raw_text:
        return ""
    try:
        parsed = json.loads(raw_text)
        if isinstance(parsed, dict):
            oauth = parsed.get("claudeAiOauth")
            if isinstance(oauth, dict):
                tok = oauth.get("accessToken") or oauth.get("access_token") or ""
                if isinstance(tok, str) and tok.strip():
                    return tok.strip()
            direct = parsed.get("accessToken") or parsed.get("access_token") or ""
            if isinstance(direct, str) and direct.strip():
                return direct.strip()
    except Exception:
        pass
    return ""


def fetch_real_claude_quota() -> dict[str, Any] | None:
    cred_path = Path.home() / ".claude" / ".credentials.json"
    token = os.environ.get("CLAUDE_OAUTH_TOKEN", "").strip()
    if not token:
        try:
            if cred_path.exists():
                token = _extract_claude_access_token(cred_path.read_text(encoding="utf-8"))
        except Exception:
            token = ""
    if not token and sys.platform == "darwin":
        kc_raw = _read_macos_keychain_secret("Claude Code-credentials")
        token = _extract_claude_access_token(kc_raw)
    if not token:
        return None

    code, data = _http_json(
        "GET",
        "https://api.anthropic.com/api/oauth/usage",
        {
            "Authorization": f"Bearer {token}",
            "anthropic-beta": "oauth-2025-04-20",
            "Accept": "application/json",
            "User-Agent": USER_AGENT,
        },
    )
    if code < 200 or code >= 300 or not isinstance(data, dict):
        return None

    now = int(time.time())
    fh = data.get("five_hour") if isinstance(data.get("five_hour"), dict) else {}
    sd = data.get("seven_day") if isinstance(data.get("seven_day"), dict) else {}
    u5 = _opt_float(fh.get("utilization"))
    u7 = _opt_float(sd.get("utilization"))
    if u5 is None and u7 is None:
        return None

    r5_epoch = _iso_to_epoch(fh.get("resets_at"))
    r7_epoch = _iso_to_epoch(sd.get("resets_at"))
    return {
        "platform": "claudeCode",
        "planLabel": "Claude OAuth Live",
        "quotaStatus": "live",
        "usedValue": round(u5, 1) if u5 is not None else None,
        "totalLimit": 100.0 if u5 is not None else None,
        "weeklyUsedValue": round(u7, 1) if u7 is not None else None,
        "weeklyTotalLimit": 100.0 if u7 is not None else None,
        "unit": "%",
        "sampledAt": now,
        "resetAt": r5_epoch,
        "weeklyResetAt": r7_epoch,
        "resetInSeconds": (r5_epoch - now) if (r5_epoch is not None and r5_epoch > now) else None,
        "weeklyResetInSeconds": (r7_epoch - now) if (r7_epoch is not None and r7_epoch > now) else None,
        "metricKind": "rollingWindow",
        "secondaryLabel": "Live OAuth API",
    }


# ==============================================================================
# Shared Event-Timestamp-Filtered JSONL Activity Counter (Never Fabricates %)
# ==============================================================================

def _extract_event_timestamp(record: Any) -> float | None:
    if not isinstance(record, dict):
        return None
    for key in ("timestamp", "created_at", "createdAt", "time", "ts", "date", "event_time", "eventTime"):
        val = record.get(key)
        if val is None or isinstance(val, bool):
            continue
        if isinstance(val, (int, float)):
            ts = float(val)
            if ts > 1e12:  # epoch milliseconds
                ts /= 1000.0
            if ts > 946684800:  # >= 2000-01-01
                return ts
        elif isinstance(val, str):
            ep = _iso_to_epoch(val)
            if ep is not None and ep > 946684800:
                return float(ep)
            num = _opt_float(val)
            if num is not None:
                if num > 1e12:
                    num /= 1000.0
                if num > 946684800:
                    return num
    for nested_key in ("payload", "meta", "metadata", "event"):
        nested = record.get(nested_key)
        if isinstance(nested, dict):
            ts = _extract_event_timestamp(nested)
            if ts is not None:
                return ts
    return None


def _count_jsonl_events_by_timestamp(
    file_paths: list[str | Path],
    now: float,
) -> tuple[int, int, float | None, float | None]:
    """Counts JSONL records using each event's own timestamp (never file mtime)."""
    count_5h = 0
    count_7d = 0
    oldest_5h: float | None = None
    oldest_7d: float | None = None
    cutoff_7d = now - 7 * 86400
    cutoff_5h = now - 5 * 3600

    for fp in file_paths:
        try:
            if os.path.getmtime(fp) < cutoff_7d:
                continue
            with open(fp, "r", encoding="utf-8", errors="ignore") as f:
                for line in f:
                    line = line.strip()
                    if not line or not line.startswith("{"):
                        continue
                    try:
                        rec = json.loads(line)
                    except Exception:
                        continue
                    ev_ts = _extract_event_timestamp(rec)
                    if ev_ts is None or ev_ts > now + 300:
                        continue
                    if ev_ts >= cutoff_7d:
                        count_7d += 1
                        if oldest_7d is None or ev_ts < oldest_7d:
                            oldest_7d = ev_ts
                        if ev_ts >= cutoff_5h:
                            count_5h += 1
                            if oldest_5h is None or ev_ts < oldest_5h:
                                oldest_5h = ev_ts
        except OSError:
            continue
    return count_5h, count_7d, oldest_5h, oldest_7d


# ==============================================================================
# Provider 2: OpenAI Codex Quota (OAuth Auto-Refresh + Strict Window Mapping)
# ==============================================================================

def _decode_jwt_claims(jwt_token: str) -> dict[str, Any]:
    parts = jwt_token.split(".")
    if len(parts) < 2:
        return {}
    b64 = parts[1].replace("-", "+").replace("_", "/")
    pad = len(b64) % 4
    if pad:
        b64 += "=" * (4 - pad)
    try:
        raw = base64.b64decode(b64)
        parsed = json.loads(raw.decode("utf-8"))
        return parsed if isinstance(parsed, dict) else {}
    except Exception:
        return {}


def _extract_codex_account_id(jwt_token: str, fallback: str = "") -> str:
    if fallback:
        return fallback
    claims = _decode_jwt_claims(jwt_token)
    auth_obj = claims.get("https://api.openai.com/auth")
    if isinstance(auth_obj, dict):
        cid = auth_obj.get("chatgpt_account_id")
        if isinstance(cid, str) and cid:
            return cid
    for key in ("chatgpt_account_id", "account_id"):
        cid = claims.get(key)
        if isinstance(cid, str) and cid:
            return cid
    return ""


def _is_jwt_expired(jwt_token: str, leeway_sec: int = 90) -> bool:
    claims = _decode_jwt_claims(jwt_token)
    exp = _opt_float(claims.get("exp"))
    if exp is None:
        return False
    return (time.time() + leeway_sec) >= exp


def _refresh_codex_auth_file(auth_path: Path, raw_doc: dict[str, Any], refresh_token: str) -> tuple[str, str]:
    """Exchanges `refresh_token` at `auth.openai.com/oauth/token` and atomically updates `auth.json`."""
    with _CODEX_REFRESH_LOCK:
        # Re-read in case `codex` CLI rotated `auth.json` concurrently
        try:
            if auth_path.exists():
                latest_doc = json.loads(auth_path.read_text(encoding="utf-8"))
                latest_tokens = latest_doc.get("tokens") if isinstance(latest_doc.get("tokens"), dict) else {}
                latest_access = latest_tokens.get("access_token") or latest_doc.get("access_token") or ""
                latest_refresh = latest_tokens.get("refresh_token") or latest_doc.get("refresh_token") or refresh_token
                latest_acct = latest_tokens.get("account_id") or latest_doc.get("account_id") or ""
                if latest_access and not _is_jwt_expired(latest_access, leeway_sec=90):
                    return latest_access, _extract_codex_account_id(latest_access, latest_acct)
                raw_doc = latest_doc
                refresh_token = latest_refresh
        except Exception:
            pass

        if not refresh_token:
            return "", ""

        code, resp = _http_json(
            "POST",
            "https://auth.openai.com/oauth/token",
            {
                "Accept": "application/json",
                "User-Agent": "codex_cli_rs/0.1.0",
            },
            payload={
                "client_id": CODEX_OAUTH_CLIENT_ID,
                "grant_type": "refresh_token",
                "refresh_token": refresh_token,
            },
        )
        if not (200 <= code < 300) or not isinstance(resp, dict):
            return "", ""

        new_access = resp.get("access_token") or ""
        if not isinstance(new_access, str) or not new_access:
            return "", ""

        new_refresh = (
            resp.get("refresh_token")
            if isinstance(resp.get("refresh_token"), str) and resp.get("refresh_token")
            else refresh_token
        )
        new_id_token = resp.get("id_token") if isinstance(resp.get("id_token"), str) else None
        acct_id = _extract_codex_account_id(new_access)

        try:
            if auth_path.exists():
                updated_doc = dict(raw_doc)
                tokens_block = dict(updated_doc.get("tokens")) if isinstance(updated_doc.get("tokens"), dict) else {}
                tokens_block["access_token"] = new_access
                tokens_block["refresh_token"] = new_refresh
                if new_id_token:
                    tokens_block["id_token"] = new_id_token
                if acct_id and not tokens_block.get("account_id"):
                    tokens_block["account_id"] = acct_id
                updated_doc["tokens"] = tokens_block
                updated_doc["last_refresh"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
                _atomic_write_text(auth_path, json.dumps(updated_doc, ensure_ascii=False, indent=2), mode=0o600)
        except Exception:
            pass

        return new_access, acct_id


def _parse_codex_rate_limit(data: dict[str, Any], now: int) -> dict[str, Any] | None:
    rl = data.get("rate_limit") if isinstance(data.get("rate_limit"), dict) else None
    if rl is None and isinstance(data.get("additional_rate_limits"), list):
        for item in data["additional_rate_limits"]:
            if isinstance(item, dict) and isinstance(item.get("rate_limit"), dict):
                rl = item["rate_limit"]
                break
    if not isinstance(rl, dict):
        return None

    raw_windows: list[tuple[str, dict[str, Any]]] = []
    for w_name in ("primary_window", "secondary_window"):
        w = rl.get(w_name)
        if isinstance(w, dict):
            raw_windows.append((w_name.replace("_window", ""), w))
    if isinstance(rl.get("windows"), list):
        for idx, w in enumerate(rl["windows"]):
            if isinstance(w, dict):
                raw_windows.append((str(w.get("name") or f"window_{idx}"), w))

    u5: float | None = None
    r5_epoch: int | None = None
    r5_in: int | None = None
    u7: float | None = None
    r7_epoch: int | None = None
    r7_in: int | None = None
    quota_windows: list[dict[str, Any]] = []

    for w_name, w in raw_windows:
        used = _opt_float(w.get("used_percent"))
        if used is None:
            continue
        used_r = round(max(0.0, min(100.0, used)), 1)
        dur = _opt_float(w.get("limit_window_seconds"))
        reset_after = _opt_float(w.get("reset_after_seconds"))
        reset_at = _positive_epoch(w.get("reset_at"))
        if reset_at is None and reset_after is not None and reset_after >= 0:
            reset_at = now + int(round(reset_after))
        if reset_after is not None and reset_after >= 0:
            reset_in: int | None = int(round(reset_after))
        elif reset_at is not None:
            reset_in = max(0, reset_at - now)
        else:
            reset_in = None

        quota_windows.append({
            "name": w_name,
            "durationSeconds": dur,
            "usedPercent": used_r,
            "resetAt": reset_at,
            "resetInSeconds": reset_in,
        })

        # Map strictly by each window's own limit_window_seconds; non-standard windows stay in quotaWindows
        if dur is not None:
            if dur >= 86400:
                if u7 is None:
                    u7, r7_epoch, r7_in = used_r, reset_at, reset_in
            elif 14400 <= dur <= 21600:
                if u5 is None:
                    u5, r5_epoch, r5_in = used_r, reset_at, reset_in
        else:
            # Fallback only when upstream omits limit_window_seconds
            if reset_in is not None and reset_in > 21600:
                if u7 is None:
                    u7, r7_epoch, r7_in = used_r, reset_at, reset_in
            elif w_name == "primary" and u5 is None:
                u5, r5_epoch, r5_in = used_r, reset_at, reset_in
            elif w_name == "secondary" and u7 is None:
                u7, r7_epoch, r7_in = used_r, reset_at, reset_in

    if not quota_windows:
        return None

    plan_raw = data.get("plan_type")
    if isinstance(plan_raw, str) and plan_raw.strip():
        clean_plan = plan_raw.strip()
        plan_label = clean_plan if clean_plan.lower().startswith("codex") else f"Codex {clean_plan.capitalize()}"
    else:
        plan_label = "Codex Live"

    return {
        "platform": "codex",
        "planLabel": plan_label,
        "quotaStatus": "live",
        "usedValue": u5,
        "totalLimit": 100.0 if u5 is not None else None,
        "weeklyUsedValue": u7,
        "weeklyTotalLimit": 100.0 if u7 is not None else None,
        "unit": "%",
        "sampledAt": now,
        "resetAt": r5_epoch,
        "weeklyResetAt": r7_epoch,
        "resetInSeconds": r5_in,
        "weeklyResetInSeconds": r7_in,
        "quotaWindows": quota_windows,
        "metricKind": "rollingWindow",
        "secondaryLabel": "wham/usage Live",
    }


def fetch_real_codex_quota() -> dict[str, Any] | None:
    auth_path = Path.home() / ".codex" / "auth.json"
    token = os.environ.get("CODEX_ACCESS_TOKEN", "").strip()
    refresh_token = os.environ.get("CODEX_REFRESH_TOKEN", "").strip()
    account_id = ""
    raw_doc: dict[str, Any] = {}

    if not token:
        try:
            if auth_path.exists():
                raw_doc = json.loads(auth_path.read_text(encoding="utf-8"))
                tokens_obj = raw_doc.get("tokens") if isinstance(raw_doc.get("tokens"), dict) else {}
                token = (tokens_obj.get("access_token") or raw_doc.get("access_token") or "").strip()
                refresh_token = refresh_token or (tokens_obj.get("refresh_token") or raw_doc.get("refresh_token") or "").strip()
                account_id = (tokens_obj.get("account_id") or raw_doc.get("account_id") or "").strip()
        except Exception:
            token = ""

    if token:
        account_id = _extract_codex_account_id(token, account_id)

    if (not token or _is_jwt_expired(token)) and refresh_token:
        refreshed_access, refreshed_acct = _refresh_codex_auth_file(auth_path, raw_doc, refresh_token)
        if refreshed_access:
            token = refreshed_access
            account_id = refreshed_acct or account_id

    def _query_wham(bearer: str, acct: str) -> tuple[int, dict[str, Any] | None]:
        hdrs = {
            "Authorization": f"Bearer {bearer}",
            "Accept": "application/json",
            "User-Agent": "codex_cli_rs/0.1.0",
        }
        if acct:
            hdrs["ChatGPT-Account-Id"] = acct
        return _http_json("GET", "https://chatgpt.com/backend-api/wham/usage", hdrs)

    if token:
        code, data = _query_wham(token, account_id)
        if code in (401, 403) and refresh_token:
            refreshed_access, refreshed_acct = _refresh_codex_auth_file(auth_path, raw_doc, refresh_token)
            if refreshed_access:
                token = refreshed_access
                account_id = refreshed_acct or account_id
                code, data = _query_wham(token, account_id)

        if 200 <= code < 300 and isinstance(data, dict):
            parsed = _parse_codex_rate_limit(data, int(time.time()))
            if parsed is not None:
                return parsed

    # Upstream unavailable: NEVER fabricate quota percentages from historical log line counts.
    # Report quota as unknown and (if local sessions exist) attach event-timestamp-filtered activity counts.
    codex_sessions = Path.home() / ".codex" / "sessions"
    try:
        if not codex_sessions.exists():
            return None
        session_files = glob.glob(str(codex_sessions / "**" / "*.jsonl"), recursive=True)
    except OSError:
        return None

    now = time.time()
    events_5h, events_7d, _, _ = _count_jsonl_events_by_timestamp(session_files, now)
    now_i = int(now)
    return {
        "platform": "codex",
        "planLabel": "Codex (Quota Unknown)",
        "quotaStatus": "unknown",
        "usedValue": None,
        "totalLimit": None,
        "weeklyUsedValue": None,
        "weeklyTotalLimit": None,
        "unit": "events",
        "localActivity5h": events_5h,
        "localActivity7d": events_7d,
        "sampledAt": now_i,
        "resetAt": None,
        "weeklyResetAt": None,
        "resetInSeconds": None,
        "weeklyResetInSeconds": None,
        "metricKind": "localActivity",
        "secondaryLabel": f"Quota unknown · 5H:{events_5h} · 7D:{events_7d} events",
    }


# ==============================================================================
# Provider 3: Google Antigravity (CLI -> Desktop LS -> Snapshot/CloudCode -> Unknown)
# ==============================================================================

def _parse_duration_seconds(text: str | None) -> int | None:
    if not text or not isinstance(text, str):
        return None
    total = 0
    matched = False
    for val_s, unit in re.findall(
        r"(\d+)\s*(days?|d|hours?|hrs?|h|minutes?|mins?|m|seconds?|secs?|s)\b",
        text,
        flags=re.IGNORECASE,
    ):
        val = int(val_s)
        u = unit.lower()
        if u.startswith("d"):
            total += val * 86400
        elif u.startswith("h"):
            total += val * 3600
        elif u.startswith("m"):
            total += val * 60
        elif u.startswith("s"):
            total += val
        matched = True
    return total if matched and total > 0 else None


def _normalize_used_pct_from_dict(d: dict[str, Any]) -> float | None:
    for key in ("usedPercent", "used_percent", "usedPercentage", "used_percentage", "utilization"):
        v = _opt_float(d.get(key))
        if v is not None:
            pct = v * 100.0 if 0.0 <= v <= 1.0 and key == "utilization" else v
            return round(max(0.0, min(100.0, pct)), 1)
    for key in ("usedFraction", "used_fraction"):
        v = _opt_float(d.get(key))
        if v is not None:
            pct = v * 100.0 if v <= 1.0 else v
            return round(max(0.0, min(100.0, pct)), 1)
    for key in ("remainingFraction", "remaining_fraction"):
        v = _opt_float(d.get(key))
        if v is not None:
            rem_pct = v * 100.0 if v <= 1.0 else v
            return round(max(0.0, min(100.0, 100.0 - rem_pct)), 1)
    for key in ("remainingPercent", "remaining_percent", "remainingPercentage", "remaining_percentage", "remaining"):
        v = _opt_float(d.get(key))
        if v is not None:
            rem_pct = v * 100.0 if 0.0 < v < 1.0 else v
            return round(max(0.0, min(100.0, 100.0 - rem_pct)), 1)
    return None


def _extract_reset_epoch_from_dict(d: dict[str, Any], now_i: int) -> int | None:
    for key in ("resetTime", "reset_time", "resetAt", "reset_at", "resetsAt", "resets_at", "nextResetTime", "refreshTime"):
        ts = _positive_epoch(d.get(key))
        if ts is not None:
            return ts
    for key in ("resetInSeconds", "reset_in_seconds", "resetAfterSeconds", "reset_after_seconds", "refreshInSeconds"):
        sec = _opt_float(d.get(key))
        if sec is not None and sec > 0:
            return now_i + int(sec)
    for key in ("description", "resetDescription", "resetText", "subtitle", "message"):
        sec = _parse_duration_seconds(d.get(key))
        if sec is not None:
            return now_i + sec
    return None


def _classify_agy_window(label: str, d: dict[str, Any], reset_epoch: int | None, now_i: int) -> str | None:
    low = label.lower()
    if any(tok in low for tok in ("weekly", "7-day", "7 day", "7d", "week")):
        return "7d"
    if any(tok in low for tok in ("five hour", "five-hour", "5-hour", "5 hour", "5h")):
        return "5h"
    win_sec = _opt_float(d.get("limitWindowSeconds") or d.get("limit_window_seconds") or d.get("windowSeconds"))
    if win_sec is not None:
        return "7d" if win_sec >= 86400 else "5h"
    if reset_epoch is not None:
        rem = reset_epoch - now_i
        if rem > 21600:
            return "7d"
        if rem > 0:
            return "5h"
    return None


def _is_agy_node_disabled(node: dict[str, Any]) -> bool:
    if node.get("disabled") is True or node.get("isDisabled") is True:
        return True
    if node.get("enabled") is False or node.get("isEnabled") is False:
        return True
    status = node.get("status")
    if isinstance(status, str) and status.strip().lower() in ("disabled", "inactive", "unavailable", "off"):
        return True
    state = node.get("state")
    if isinstance(state, str) and state.strip().lower() in ("disabled", "inactive", "unavailable"):
        return True
    return False


def _detect_agy_model_group(label: str) -> tuple[str, int]:
    """Classifies a node's model group key and group priority."""
    low = label.lower()
    if any(h in low for h in ("lite", "autocomplete", "image", "tab")):
        return "hidden_auxiliary", -20
    if "claude" in low or "gpt" in low or "openai" in low or "anthropic" in low or "third" in low:
        return "third_party", 1
    if "gemini" in low:
        # Prefer ordinary Gemini pool over version-specific specialized buckets (e.g. argon)
        if any(spec in low for spec in ("argon", "carbon", "neon", "hydrogen", "experimental")):
            return "gemini_specialized", 5
        return "gemini", 10
    return "default", 3


def _extract_antigravity_windows_from_json(
    data: Any,
    now_i: int,
) -> tuple[float | None, int | None, float | None, int | None, str]:
    groups: dict[str, dict[str, Any]] = {}

    def walk(node: Any, ctx_label: str = "", group_key: str | None = None, group_prio: int = 0) -> None:
        if isinstance(node, list):
            for item in node:
                walk(item, ctx_label, group_key, group_prio)
            return
        if not isinstance(node, dict):
            return
        if _is_agy_node_disabled(node):
            return

        own_parts = [
            str(node.get(k))
            for k in ("id", "bucketId", "groupId", "groupName", "name", "displayName", "title", "label", "cadence", "window", "model", "modelId")
            if isinstance(node.get(k), str) and node.get(k)
        ]
        label = " ".join(own_parts) if own_parts else ""
        combined_label = f"{ctx_label} {label}".strip()

        cur_group, cur_prio = group_key, group_prio
        if label:
            detected_g, detected_p = _detect_agy_model_group(label)
            if detected_g != "default" or cur_group is None:
                cur_group, cur_prio = detected_g, detected_p

        qinfo = node.get("quotaInfo") if isinstance(node.get("quotaInfo"), dict) else None
        if qinfo is not None and _is_agy_node_disabled(qinfo):
            return

        target = qinfo if qinfo is not None else node
        used = _normalize_used_pct_from_dict(target)
        if used is None and qinfo is not None:
            used = _normalize_used_pct_from_dict(node)

        if used is not None:
            reset_ep = _extract_reset_epoch_from_dict(target, now_i) or _extract_reset_epoch_from_dict(node, now_i)
            bucket = _classify_agy_window(combined_label, target, reset_ep, now_i)
            if bucket in ("5h", "7d"):
                g_key = cur_group or _detect_agy_model_group(combined_label)[0]
                g_prio = cur_prio if cur_group is not None else _detect_agy_model_group(combined_label)[1]
                # Skip hidden auxiliary buckets completely when selecting user-facing quota
                if g_key != "hidden_auxiliary":
                    entry = groups.setdefault(
                        g_key,
                        {"priority": g_prio, "cands_5h": [], "cands_7d": []},
                    )
                    entry["priority"] = max(entry["priority"], g_prio)
                    item_prio = 1 if reset_ep is not None else 0
                    if bucket == "5h":
                        entry["cands_5h"].append((item_prio, used, reset_ep))
                    else:
                        entry["cands_7d"].append((item_prio, used, reset_ep))

        for k, v in node.items():
            if isinstance(v, (dict, list)):
                next_ctx = f"{combined_label} {k}".strip() if k not in ("quotaInfo",) else combined_label
                walk(v, next_ctx, cur_group, cur_prio)

    walk(data)

    u5: float | None = None
    r5: int | None = None
    u7: float | None = None
    r7: int | None = None

    if groups:
        # Step 1: Select ONE winning model group first (never mix 5H and 7D across different groups!)
        def group_rank(item: tuple[str, dict[str, Any]]) -> tuple[int, int, float]:
            _, g = item
            has_both = int(bool(g["cands_5h"]) and bool(g["cands_7d"]))
            max_used = max(
                [x[1] for x in g["cands_5h"]] + [x[1] for x in g["cands_7d"]],
                default=0.0,
            )
            return (g["priority"], has_both, max_used)

        _, chosen = max(groups.items(), key=group_rank)
        # Step 2: Read both windows strictly from the chosen group; missing window remains None
        if chosen["cands_5h"]:
            chosen["cands_5h"].sort(key=lambda x: (x[0], x[1]), reverse=True)
            _, u5, r5 = chosen["cands_5h"][0]
        if chosen["cands_7d"]:
            chosen["cands_7d"].sort(key=lambda x: (x[0], x[1]), reverse=True)
            _, u7, r7 = chosen["cands_7d"][0]

    plan = "Antigravity Live"
    if isinstance(data, dict):
        user_status = data.get("userStatus") if isinstance(data.get("userStatus"), dict) else data
        plan_status = user_status.get("planStatus") if isinstance(user_status.get("planStatus"), dict) else {}
        plan_info = plan_status.get("planInfo") if isinstance(plan_status.get("planInfo"), dict) else {}
        tier_name = (
            plan_info.get("planName")
            or plan_info.get("teamsTier")
            or user_status.get("planName")
            or user_status.get("plan_tier")
            or user_status.get("planTier")
        )
        if isinstance(tier_name, str) and tier_name.strip():
            t_clean = tier_name.strip()
            plan = t_clean if t_clean.lower().startswith("antigravity") else f"Antigravity {t_clean}"
    return u5, r5, u7, r7, plan


def _parse_antigravity_cli_text(text: str, now_i: int) -> tuple[float | None, int | None, float | None, int | None]:
    u5: float | None = None
    r5: int | None = None
    u7: float | None = None
    r7: int | None = None

    def extract_section(pattern: str, stop_pattern: str) -> tuple[float | None, int | None]:
        m = re.search(pattern, text, flags=re.IGNORECASE)
        if not m:
            return None, None
        tail = text[m.start() : m.start() + 320]
        stop_m = re.search(stop_pattern, tail[1:], flags=re.IGNORECASE)
        window_slice = tail[: stop_m.start() + 1] if stop_m else tail
        pct_m = re.search(r"(\d+(?:\.\d+)?)\s*%", window_slice)
        if not pct_m:
            return None, None
        val = float(pct_m.group(1))
        is_remaining = "remaining" in window_slice[:120].lower() or "left" in window_slice[:120].lower()
        used = round(max(0.0, min(100.0, (100.0 - val) if is_remaining else val)), 1)
        sec = _parse_duration_seconds(window_slice)
        reset_ep = (now_i + sec) if sec is not None else None
        return used, reset_ep

    u5, r5 = extract_section(r"five[-\s]?hour\s+limit", r"weekly\s+limit")
    u7, r7 = extract_section(r"weekly\s+limit", r"five[-\s]?hour\s+limit")
    return u5, r5, u7, r7


def _looks_like_agy_auth_prompt(text: str) -> bool:
    low = text.lower()
    return any(
        tok in low
        for tok in (
            "not signed in",
            "sign in",
            "sign-in",
            "accounts.google.com",
            "oauth",
            "authenticate",
            "authorization url",
            "login",
            "session expired",
        )
    )


def _fetch_antigravity_via_cli() -> dict[str, Any] | None:
    """Priority 1: Antigravity CLI (`agy -p /usage --output-format json` / text) with headless guard & cooldown."""
    global _AGY_CLI_AUTH_COOLDOWN_UNTIL
    agy_bin = find_antigravity_cli()
    if not agy_bin:
        return None

    now_f = time.time()
    if now_f < _AGY_CLI_AUTH_COOLDOWN_UNTIL:
        return None

    now_i = int(now_f)
    u5: float | None = None
    r5: int | None = None
    u7: float | None = None
    r7: int | None = None
    plan = "Antigravity CLI Live"

    # Keep local OS keyring access intact while suppressing browser auto-launch if a token expires.
    headless_env = dict(os.environ)
    headless_env["NO_BROWSER"] = "1"
    headless_env["BROWSER"] = "false"

    for cmd in (
        [agy_bin, "-p", "/usage", "--output-format", "json"],
        [agy_bin, "-p", "/usage"],
    ):
        try:
            proc = subprocess.run(
                cmd,
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                timeout=30,
                encoding="utf-8",
                errors="ignore",
                env=headless_env,
            )
        except subprocess.TimeoutExpired:
            _AGY_CLI_AUTH_COOLDOWN_UNTIL = time.time() + 600
            print(
                "[KIWI Antigravity] agy CLI timed out (possibly awaiting login). "
                "Pausing CLI probe for 10m; run `agy` in terminal to re-authenticate.",
                file=sys.stderr,
            )
            return None
        except Exception:
            continue

        out = (proc.stdout or "").strip()
        err = (proc.stderr or "").strip()
        combined = f"{out}\n{err}"
        if _looks_like_agy_auth_prompt(combined):
            _AGY_CLI_AUTH_COOLDOWN_UNTIL = time.time() + 600
            print(
                "[KIWI Antigravity] agy CLI requires login (token missing/expired). "
                "Pausing CLI probe for 10m to prevent browser popups; run `agy` once in terminal.",
                file=sys.stderr,
            )
            return None

        if not out:
            continue
        if out.startswith("{") or out.startswith("["):
            try:
                parsed = json.loads(out)
                u5, r5, u7, r7, plan = _extract_antigravity_windows_from_json(parsed, now_i)
                if u5 is not None or u7 is not None:
                    break
            except Exception:
                pass
        u5, r5, u7, r7 = _parse_antigravity_cli_text(out, now_i)
        if u5 is not None or u7 is not None:
            break

    if u5 is None and u7 is None:
        return None

    return {
        "platform": "antigravity",
        "planLabel": plan,
        "usedValue": u5,
        "totalLimit": 100.0 if u5 is not None else None,
        "weeklyUsedValue": u7,
        "weeklyTotalLimit": 100.0 if u7 is not None else None,
        "unit": "%",
        "sampledAt": now_i,
        "resetAt": r5,
        "weeklyResetAt": r7,
        "quotaStatus": "live",
        "resetInSeconds": max(0, r5 - now_i) if r5 is not None else None,
        "weeklyResetInSeconds": max(0, r7 - now_i) if r7 is not None else None,
        "metricKind": "rollingWindow",
        "secondaryLabel": f"agy CLI ({platform.system()})",
    }


def _discover_antigravity_ls_processes() -> list[dict[str, Any]]:
    """Auto-detects running Antigravity Language Server on Windows, macOS, and Linux."""
    os_name = platform.system()
    raw_entries: list[tuple[int, str]] = []

    if os_name == "Windows":
        ps_cmd = (
            "Get-CimInstance Win32_Process | "
            "Where-Object { $_.CommandLine -and $_.CommandLine -match 'language_server' } | "
            'ForEach-Object { "$($_.ProcessId)`t$($_.CommandLine)" }'
        )
        try:
            proc = subprocess.run(
                ["powershell", "-NoProfile", "-NonInteractive", "-Command", ps_cmd],
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                timeout=8,
                encoding="utf-8",
                errors="ignore",
            )
            for line in (proc.stdout or "").splitlines():
                if "\t" not in line:
                    continue
                pid_s, cmdline = line.split("\t", 1)
                if pid_s.strip().isdigit():
                    raw_entries.append((int(pid_s.strip()), cmdline))
        except Exception:
            pass
    else:
        try:
            proc = subprocess.run(
                ["ps", "-ax", "-o", "pid=,command="],
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                timeout=6,
                encoding="utf-8",
                errors="ignore",
            )
            for line in (proc.stdout or "").splitlines():
                m = re.match(r"^\s*(\d+)\s+(.*)$", line)
                if m:
                    raw_entries.append((int(m.group(1)), m.group(2)))
        except Exception:
            pass

    matches: list[dict[str, Any]] = []
    for pid, cmdline in raw_entries:
        low = cmdline.lower()
        if "language_server" not in low:
            continue
        if "antigravity" not in low and "codeium" not in low:
            continue
        csrf_m = re.search(r'--csrf_token(?:=|\s+)([^\s"\']+)', cmdline)
        ext_port_m = re.search(r"--extension_server_port(?:=|\s+)(\d+)", cmdline)
        ext_csrf_m = re.search(r'--extension_server_csrf_token(?:=|\s+)([^\s"\']+)', cmdline)
        csrf = csrf_m.group(1) if csrf_m else ""
        ext_port = int(ext_port_m.group(1)) if ext_port_m else None
        ext_csrf = ext_csrf_m.group(1) if ext_csrf_m else csrf
        if not csrf and ext_port is None:
            continue
        matches.append({
            "pid": pid,
            "csrf": csrf,
            "ext_port": ext_port,
            "ext_csrf": ext_csrf,
            "is_antigravity": "antigravity" in low,
        })
    matches.sort(key=lambda x: x["is_antigravity"], reverse=True)
    return matches


def _discover_listening_ports_for_pid(pid: int) -> list[int]:
    os_name = platform.system()
    ports: list[int] = []
    seen: set[int] = set()

    if os_name == "Windows":
        try:
            proc = subprocess.run(
                ["netstat", "-ano", "-p", "TCP"],
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                timeout=6,
                encoding="utf-8",
                errors="ignore",
            )
            for line in (proc.stdout or "").splitlines():
                parts = line.split()
                if len(parts) >= 5 and parts[3].upper() == "LISTENING" and parts[4] == str(pid):
                    local_addr = parts[1]
                    if ":" in local_addr:
                        port_s = local_addr.rsplit(":", 1)[-1]
                        if port_s.isdigit():
                            port = int(port_s)
                            if port not in seen:
                                seen.add(port)
                                ports.append(port)
        except Exception:
            pass
    else:
        try:
            proc = subprocess.run(
                ["lsof", "-nP", "-iTCP", "-sTCP:LISTEN", "-a", "-p", str(pid)],
                stdin=subprocess.DEVNULL,
                capture_output=True,
                text=True,
                timeout=6,
                encoding="utf-8",
                errors="ignore",
            )
            for line in (proc.stdout or "").splitlines():
                m = re.search(r":(\d+)\s+\(LISTEN\)", line)
                if m:
                    port = int(m.group(1))
                    if port not in seen:
                        seen.add(port)
                        ports.append(port)
        except Exception:
            pass
    return ports


def _fetch_antigravity_via_desktop_ls() -> dict[str, Any] | None:
    """Priority 2: Running Antigravity Desktop App local Language Server over Connect-RPC."""
    procs = _discover_antigravity_ls_processes()
    if not procs:
        return None

    now_i = int(time.time())
    rpc_paths = (
        "/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary",
        "/exa.language_server_pb.LanguageServerService/GetUserStatus",
    )
    req_body = {"metadata": {"ideName": "antigravity", "extensionName": "antigravity", "locale": "en"}}

    for info in procs:
        ports = _discover_listening_ports_for_pid(info["pid"])
        candidates: list[tuple[str, int, str]] = []
        for port in ports:
            candidates.append(("https", port, info["csrf"]))
        if info["ext_port"] is not None:
            candidates.append(("http", info["ext_port"], info["ext_csrf"]))

        for scheme, port, token in candidates:
            headers = {
                "Connect-Protocol-Version": "1",
                "Accept": "application/json",
            }
            if token:
                headers["X-Codeium-Csrf-Token"] = token

            for path in rpc_paths:
                url = f"{scheme}://127.0.0.1:{port}{path}"
                code, data = _http_json(
                    "POST",
                    url,
                    headers,
                    payload=req_body,
                    timeout=3.0,
                    insecure_tls=(scheme == "https"),
                )
                if 200 <= code < 300 and isinstance(data, dict):
                    u5, r5, u7, r7, plan = _extract_antigravity_windows_from_json(data, now_i)
                    if u5 is not None or u7 is not None:
                        return {
                            "platform": "antigravity",
                            "planLabel": plan,
                            "usedValue": u5,
                            "totalLimit": 100.0 if u5 is not None else None,
                            "weeklyUsedValue": u7,
                            "weeklyTotalLimit": 100.0 if u7 is not None else None,
                            "unit": "%",
                            "sampledAt": now_i,
                            "resetAt": r5,
                            "weeklyResetAt": r7,
                            "quotaStatus": "live",
                            "resetInSeconds": max(0, r5 - now_i) if r5 is not None else None,
                            "weeklyResetInSeconds": max(0, r7 - now_i) if r7 is not None else None,
                            "metricKind": "rollingWindow",
                            "secondaryLabel": f"Desktop LS ({platform.system()})",
                        }
    return None


def _fetch_antigravity_from_snapshot() -> dict[str, Any] | None:
    """Priority 3a: Reads Antigravity CLI StatusLine / quota snapshot JSON if present and fresh."""
    home = Path.home()
    candidates: list[Path] = []
    env_snap = os.environ.get("KIWI_AGY_SNAPSHOT_PATH", "").strip()
    if env_snap:
        candidates.append(Path(env_snap).expanduser())
    candidates.extend([
        home / ".gemini" / "antigravity-cli" / "quota_snapshot.json",
        home / ".gemini" / "antigravity" / "quota_snapshot.json",
    ])

    now = time.time()
    for snap_path in candidates:
        try:
            if not snap_path.is_file():
                continue
            mtime = snap_path.stat().st_mtime
            if (now - mtime) > AGY_SNAPSHOT_MAX_AGE_SEC:
                continue
            raw_doc = json.loads(snap_path.read_text(encoding="utf-8"))
        except Exception:
            continue

        if not isinstance(raw_doc, dict) or not isinstance(raw_doc.get("quota"), dict):
            continue

        sampled_at = (
            _positive_epoch(raw_doc.get("sampledAt"))
            or _positive_epoch(raw_doc.get("timestamp"))
            or int(mtime)
        )
        if (now - sampled_at) > AGY_SNAPSHOT_MAX_AGE_SEC:
            continue

        u5, r5, u7, r7, plan = _extract_antigravity_windows_from_json(raw_doc, sampled_at)
        if u5 is not None or u7 is not None:
            now_i = int(now)
            return {
                "platform": "antigravity",
                "planLabel": plan,
                "quotaStatus": "live",
                "usedValue": u5,
                "totalLimit": 100.0 if u5 is not None else None,
                "weeklyUsedValue": u7,
                "weeklyTotalLimit": 100.0 if u7 is not None else None,
                "unit": "%",
                "sampledAt": sampled_at,
                "resetAt": r5,
                "weeklyResetAt": r7,
                "resetInSeconds": (r5 - now_i) if (r5 is not None and r5 > now_i) else None,
                "weeklyResetInSeconds": (r7 - now_i) if (r7 is not None and r7 > now_i) else None,
                "metricKind": "rollingWindow",
                "secondaryLabel": "CLI StatusLine Live",
            }
    return None


def _extract_bearer_from_secret(raw_text: str) -> str:
    text = raw_text.strip()
    if not text:
        return ""
    if text.startswith("{"):
        try:
            doc = json.loads(text)
            if isinstance(doc, dict):
                for key in ("access_token", "accessToken", "oauth_token", "oauthToken"):
                    val = doc.get(key)
                    if isinstance(val, str) and val.strip():
                        return val.strip()
                for nested_key in ("token", "tokens", "credentials", "oauth"):
                    nested = doc.get(nested_key)
                    if isinstance(nested, dict):
                        for key in ("access_token", "accessToken"):
                            val = nested.get(key)
                            if isinstance(val, str) and val.strip():
                                return val.strip()
            return ""
        except Exception:
            return ""
    return _clean_bearer_token(text)


def _get_antigravity_oauth_token() -> str:
    env_tok = _clean_bearer_token(os.environ.get("ANTIGRAVITY_ACCESS_TOKEN", ""))
    if env_tok:
        return env_tok

    home = Path.home()
    token_files = (
        home / ".gemini" / "antigravity-cli" / "antigravity-oauth-token",
        home / ".gemini" / "antigravity-cli" / "oauth_creds.json",
        home / ".gemini" / "antigravity" / "antigravity-oauth-token",
    )
    for fp in token_files:
        try:
            if fp.is_file():
                tok = _extract_bearer_from_secret(fp.read_text(encoding="utf-8"))
                if tok:
                    return tok
        except OSError:
            continue

    if sys.platform == "darwin":
        kc_raw = _read_macos_keychain_secret("gemini", "antigravity")
        tok = _extract_bearer_from_secret(kc_raw)
        if tok:
            return tok

    return ""


def _fetch_antigravity_from_cloudcode_api() -> dict[str, Any] | None:
    """Priority 3b: Queries Google Cloud Code internal quota endpoints with local CLI OAuth token."""
    token = _get_antigravity_oauth_token()
    if not token:
        return None

    headers = {
        "Authorization": f"Bearer {token}",
        "Accept": "application/json",
        "User-Agent": "antigravity/1.104.0",
    }
    bases = (
        "https://cloudcode-pa.googleapis.com",
        "https://daily-cloudcode-pa.googleapis.com",
    )
    now_i = int(time.time())

    for base in bases:
        for endpoint, sec_label in (
            ("/v1internal:retrieveUserQuotaSummary", "Cloud Code API"),
            ("/v1internal:fetchAvailableModels", "Cloud Code Models API"),
        ):
            code, data = _http_json("POST", f"{base}{endpoint}", headers, payload={})
            if 200 <= code < 300 and isinstance(data, dict):
                u5, r5, u7, r7, plan = _extract_antigravity_windows_from_json(data, now_i)
                if u5 is not None or u7 is not None:
                    return {
                        "platform": "antigravity",
                        "planLabel": plan,
                        "quotaStatus": "live",
                        "usedValue": u5,
                        "totalLimit": 100.0 if u5 is not None else None,
                        "weeklyUsedValue": u7,
                        "weeklyTotalLimit": 100.0 if u7 is not None else None,
                        "unit": "%",
                        "sampledAt": now_i,
                        "resetAt": r5,
                        "weeklyResetAt": r7,
                        "resetInSeconds": (r5 - now_i) if (r5 is not None and r5 > now_i) else None,
                        "weeklyResetInSeconds": (r7 - now_i) if (r7 is not None and r7 > now_i) else None,
                        "metricKind": "rollingWindow",
                        "secondaryLabel": sec_label,
                    }
    return None


def fetch_real_antigravity_quota(cap_5h: int = 1200, cap_7d: int = 6000) -> dict[str, Any] | None:
    # Priority 1: Antigravity CLI (`agy -p /usage`) if installed
    # Priority 2: Running Antigravity Desktop App local Language Server (Windows / macOS / Linux)
    # Priority 3: Local StatusLine snapshot JSON / Cloud Code internal quota API
    for fetcher in (
        _fetch_antigravity_via_cli,
        _fetch_antigravity_via_desktop_ls,
        _fetch_antigravity_from_snapshot,
        _fetch_antigravity_from_cloudcode_api,
    ):
        try:
            res = fetcher()
            if res is not None:
                return res
        except Exception:
            continue

    # Priority 4: Upstream unavailable -> NEVER fabricate quota percentages from historical logs.
    # Count recent events by each line's own timestamp and report quotaStatus="unknown".
    home = Path.home()
    brain_dirs = (
        home / ".gemini" / "antigravity" / "brain",
        home / ".gemini" / "antigravity-cli" / "brain",
    )
    transcript_files: list[str | Path] = []
    for brain_dir in brain_dirs:
        try:
            if not brain_dir.exists() or not brain_dir.is_dir():
                continue
            entries = list(brain_dir.iterdir())
        except OSError:
            continue
        for conv_dir in entries:
            try:
                if not conv_dir.is_dir():
                    continue
                transcript = conv_dir / ".system_generated" / "logs" / "transcript.jsonl"
                if transcript.exists():
                    transcript_files.append(transcript)
            except OSError:
                continue

    if not transcript_files:
        return None

    now = time.time()
    steps_5h, steps_7d, _, _ = _count_jsonl_events_by_timestamp(transcript_files, now)
    now_i = int(now)
    return {
        "platform": "antigravity",
        "planLabel": "Antigravity (Quota Unknown)",
        "quotaStatus": "unknown",
        "usedValue": None,
        "totalLimit": None,
        "weeklyUsedValue": None,
        "weeklyTotalLimit": None,
        "unit": "steps",
        "localActivity5h": steps_5h,
        "localActivity7d": steps_7d,
        "sampledAt": now_i,
        "resetAt": None,
        "weeklyResetAt": None,
        "resetInSeconds": None,
        "weeklyResetInSeconds": None,
        "metricKind": "localActivity",
        "secondaryLabel": f"Quota unknown · 5H:{steps_5h} · 7D:{steps_7d} steps",
    }


# ==============================================================================
# Snapshot Protection, Payload Assembly & Remote Cloud Relays
# ==============================================================================

def _is_valid_quota_account(acct: dict[str, Any]) -> bool:
    if acct.get("quotaStatus") == "unknown":
        return False
    return (
        acct.get("usedValue") is not None
        or acct.get("weeklyUsedValue") is not None
        or bool(acct.get("quotaWindows"))
    )


def collect_raw_quota_snapshot(agy_5h_cap: int, agy_7d_cap: int) -> dict[str, Any] | None:
    """Collects a fresh quota snapshot. Returns None when no valid quota samples were obtained."""
    global _LAST_VALID_RAW_SNAPSHOT
    accounts_by_platform: dict[str, dict[str, Any]] = {}

    providers = (
        ("antigravity", lambda: fetch_real_antigravity_quota(agy_5h_cap, agy_7d_cap)),
        ("codex", fetch_real_codex_quota),
        ("claudeCode", fetch_real_claude_quota),
    )
    for name, fn in providers:
        try:
            item = fn()
            if item is not None and "platform" in item:
                accounts_by_platform[item["platform"]] = item
        except Exception as exc:
            print(f"[KIWI Bridge] {name} fetch error: {exc}", file=sys.stderr)

    try:
        if STATE_OVERRIDE_PATH.exists():
            file_mtime = int(STATE_OVERRIDE_PATH.stat().st_mtime)
            saved = json.loads(STATE_OVERRIDE_PATH.read_text(encoding="utf-8"))
            if isinstance(saved, dict):
                saved_root_ts = _positive_epoch(saved.get("sampledAt")) or file_mtime
                for override in saved.get("accounts", []):
                    if isinstance(override, dict) and "platform" in override:
                        entry = dict(override)
                        item_ts = _positive_epoch(entry.get("sampledAt"))
                        entry["sampledAt"] = item_ts if item_ts is not None else saved_root_ts
                        accounts_by_platform[entry["platform"]] = entry
    except Exception:
        pass

    account_list = list(accounts_by_platform.values())
    valid_accounts = [acct for acct in account_list if _is_valid_quota_account(acct)]
    if not valid_accounts:
        return None

    item_epochs = [
        ts for item in valid_accounts
        if (ts := _positive_epoch(item.get("sampledAt"))) is not None
    ]
    # Derive top-level `sampledAt` from actual valid item sample epochs so stale override files
    # NEVER get re-stamped with `now_i` on subsequent reads!
    payload_sampled_at = max(item_epochs) if item_epochs else int(time.time())
    raw_payload = {
        "sampledAt": payload_sampled_at,
        "accounts": account_list,
    }
    with _LAST_VALID_LOCK:
        _LAST_VALID_RAW_SNAPSHOT = raw_payload
    return raw_payload


def get_cached_raw_snapshot() -> dict[str, Any] | None:
    with _LAST_VALID_LOCK:
        return dict(_LAST_VALID_RAW_SNAPSHOT) if _LAST_VALID_RAW_SNAPSHOT is not None else None


def build_quota_payload(
    agy_5h_cap: int,
    agy_7d_cap: int,
    e2e_key: str = "",
    *,
    allow_cached: bool = False,
) -> dict[str, Any] | None:
    raw_payload = collect_raw_quota_snapshot(agy_5h_cap, agy_7d_cap)
    if raw_payload is None:
        if allow_cached:
            raw_payload = get_cached_raw_snapshot()
        if raw_payload is None:
            return None
    if e2e_key:
        return encrypt_envelope(raw_payload, e2e_key)
    return raw_payload


def push_to_private_gist(gist_id: str, gist_token: str, payload: dict[str, Any]) -> bool:
    clean_id = _clean_gist_id(gist_id)
    clean_tok = _clean_bearer_token(gist_token)
    if not clean_id or not clean_tok:
        print("[KIWI Gist Relay] Missing Gist ID or Gist Token", file=sys.stderr)
        return False
    code, _ = _http_json(
        "PATCH",
        f"https://api.github.com/gists/{clean_id}",
        {
            "Authorization": f"Bearer {clean_tok}",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": USER_AGENT,
        },
        payload={
            "files": {
                "kiwi_quota.json": {
                    "content": json.dumps(payload, ensure_ascii=False, indent=2)
                }
            }
        },
    )
    if code in (401, 403):
        print(
            f"[KIWI Gist Relay] HTTP {code}: 请检查 --gist-token 是否有效，且已勾选 GitHub Classic PAT 的 `gist` 权限（或 Fine-grained PAT 的 Account -> Gists 读写权限）",
            file=sys.stderr,
        )
    elif code == 404:
        print(f"[KIWI Gist Relay] HTTP 404: 未找到 Gist `{clean_id}`，或该 Token 无此 Gist 写入权限", file=sys.stderr)
    return 200 <= code < 300


def push_to_remote_worker(worker_url: str, auth_token: str, payload: dict[str, Any]) -> bool:
    headers = {"User-Agent": USER_AGENT}
    clean_tok = _clean_bearer_token(auth_token)
    if clean_tok:
        headers["Authorization"] = f"Bearer {clean_tok}"
    code, _ = _http_json("PUT", worker_url, headers, payload=payload)
    return 200 <= code < 300


# ==============================================================================
# Threaded HTTP Bridge Server (IPv4 + IPv6)
# ==============================================================================

class KIWIHTTPServer(ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True

    def __init__(self, server_address: tuple[str, int], RequestHandlerClass: type[BaseHTTPRequestHandler]):
        host = server_address[0]
        if ":" in host:
            self.address_family = socket.AF_INET6
        super().__init__(server_address, RequestHandlerClass)


class QuotaBridgeHandler(BaseHTTPRequestHandler):
    agy_5h_cap = 1200
    agy_7d_cap = 6000
    auth_token = ""
    e2e_key = ""
    enable_write = False

    def _is_authorized(self) -> bool:
        if not self.auth_token:
            return True
        header = self.headers.get("Authorization", "").strip()
        parts = header.split(None, 1)
        if len(parts) != 2 or parts[0].lower() != "bearer":
            return False
        provided = parts[1].strip()
        return hmac.compare_digest(provided, self.auth_token)

    def _send_json(self, status: int, body: bytes) -> None:
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        if not self._is_authorized():
            self._send_json(401, b'{"error":"Unauthorized"}')
            return

        route = urllib.parse.urlsplit(self.path).path
        if route in ("/api/v1/quota", "/"):
            try:
                payload_obj = build_quota_payload(
                    self.agy_5h_cap,
                    self.agy_7d_cap,
                    self.e2e_key,
                    allow_cached=True,
                )
            except Exception as exc:
                self._send_json(500, json.dumps({"error": str(exc)}, ensure_ascii=False).encode("utf-8"))
                return

            if payload_obj is None:
                self._send_json(503, b'{"error":"No valid quota samples available"}')
                return

            payload = json.dumps(payload_obj, ensure_ascii=False, indent=2).encode("utf-8")
            self._send_json(200, payload)
        else:
            self._send_json(404, b'{"error":"Not Found"}')

    def do_POST(self) -> None:
        if not self.enable_write:
            self._send_json(
                403,
                b'{"error":"Write endpoint disabled (start with --enable-write to allow overrides)"}',
            )
            return
        if not self._is_authorized():
            self._send_json(401, b'{"error":"Unauthorized"}')
            return

        route = urllib.parse.urlsplit(self.path).path
        if route == "/api/v1/quota":
            try:
                length = int(self.headers.get("Content-Length", "0"))
            except ValueError:
                self._send_json(400, b'{"error":"Invalid Content-Length header"}')
                return

            if length <= 0 or length > 65536:
                status = 413 if length > 65536 else 400
                msg = b'{"error":"Payload too large"}' if status == 413 else b'{"error":"Empty or invalid payload length"}'
                self._send_json(status, msg)
                return

            try:
                raw = self.rfile.read(length).decode("utf-8", errors="strict")
                parsed = json.loads(raw)
                if not isinstance(parsed, dict) or not isinstance(parsed.get("accounts"), list):
                    raise ValueError("Payload must be a JSON object containing an 'accounts' array")
                write_ts = _positive_epoch(parsed.get("sampledAt")) or int(time.time())
                normalized_accounts: list[dict[str, Any]] = []
                for acct in parsed["accounts"]:
                    if isinstance(acct, dict) and "platform" in acct:
                        acct_copy = dict(acct)
                        acct_ts = _positive_epoch(acct_copy.get("sampledAt"))
                        acct_copy["sampledAt"] = acct_ts if acct_ts is not None else write_ts
                        normalized_accounts.append(acct_copy)
                normalized_payload = dict(parsed)
                normalized_payload["sampledAt"] = write_ts
                normalized_payload["accounts"] = normalized_accounts
                with _STATE_WRITE_LOCK:
                    _atomic_write_text(
                        STATE_OVERRIDE_PATH,
                        json.dumps(normalized_payload, ensure_ascii=False, indent=2),
                    )
                self._send_json(200, b'{"ok":true}')
            except Exception as exc:
                self._send_json(400, json.dumps({"error": str(exc)}, ensure_ascii=False).encode("utf-8"))
        else:
            self._send_json(404, b'{"error":"Not Found"}')

    def log_message(self, fmt: str, *args: Any) -> None:
        print(f"[KIWI Bridge] {self.address_string()} - {fmt % args}")


def detect_lan_ip() -> str:
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("8.8.8.8", 80))
            return s.getsockname()[0]
    except Exception:
        return "127.0.0.1"


def should_start_http_server(
    has_cloud_relay: bool,
    serve_http: bool,
    host_explicit: bool,
    port_explicit: bool,
    enable_write: bool,
) -> bool:
    """In zero-port cloud push mode (Gist/Worker only), skip binding any local HTTP port unless explicitly requested."""
    if not has_cloud_relay:
        return True
    return bool(serve_http or host_explicit or port_explicit or enable_write)


def run_relay_once(
    agy_5h_cap: int,
    agy_7d_cap: int,
    e2e_key: str,
    gist_id: str,
    gist_token: str,
    push_url: str,
    auth_token: str,
) -> bool:
    payload = build_quota_payload(agy_5h_cap, agy_7d_cap, e2e_key, allow_cached=False)
    if payload is None:
        print("[KIWI Relay] SKIPPED push: no valid quota samples collected (preserving last cloud snapshot).")
        return False
    any_ok = False
    clean_gist_id = _clean_gist_id(gist_id)
    clean_gist_tok = _clean_bearer_token(gist_token)
    if clean_gist_id and clean_gist_tok:
        ok = push_to_private_gist(clean_gist_id, clean_gist_tok, payload)
        print(f"[KIWI Gist Relay] {'OK' if ok else 'FAILED'} -> gist://{clean_gist_id} (E2E={'ON' if e2e_key else 'OFF'})")
        any_ok = any_ok or ok
    if push_url:
        ok = push_to_remote_worker(push_url, auth_token, payload)
        print(f"[KIWI Worker Relay] {'OK' if ok else 'FAILED'} -> {push_url}")
        any_ok = any_ok or ok
    return any_ok


def main() -> None:
    parser = argparse.ArgumentParser(
        description="KIWI Real AI Quota Bridge & Secure Remote Relay (auto-installs Antigravity CLI `agy` by default with no arguments)"
    )
    parser.add_argument(
        "--skip-install",
        "--no-auto-install-agy",
        dest="skip_install",
        action="store_true",
        help="Skip automatic Antigravity CLI (`agy`) detection/installation on startup",
    )
    parser.add_argument(
        "--auto-install-agy",
        action="store_true",
        help="(Enabled by default; kept for backward compatibility) Automatically install Antigravity CLI (`agy`) if missing",
    )
    parser.add_argument(
        "--reinstall-agy",
        action="store_true",
        help="Force download and install/update the official Antigravity CLI (`agy`)",
    )
    parser.add_argument(
        "--install-only",
        action="store_true",
        help="Ensure/install the official Antigravity CLI (`agy`) and exit without starting the bridge",
    )
    parser.add_argument("--host", default=None, help="Bind host for local HTTP server (default: 0.0.0.0 when HTTP server is enabled)")
    parser.add_argument("--port", type=int, default=None, help="Port for local HTTP server (default: 8765 when HTTP server is enabled)")
    parser.add_argument("--serve-http", action="store_true", help="Explicitly enable local HTTP server alongside Gist/Worker cloud push")
    parser.add_argument(
        "--auth-token",
        default=os.environ.get("KIWI_AUTH_TOKEN", ""),
        help="Bearer token (auto-generated automatically when binding to non-loopback hosts if omitted; env: KIWI_AUTH_TOKEN)",
    )
    parser.add_argument("--enable-write", action="store_true", help="Explicitly enable authenticated POST /api/v1/quota local override writes (disabled by default)")
    parser.add_argument(
        "--e2e-key",
        default=os.environ.get("KIWI_E2E_KEY", ""),
        help="Optional AES-256-GCM E2E passphrase (matches KIWI iOS CryptoKit; env: KIWI_E2E_KEY)",
    )
    parser.add_argument(
        "--gist-id",
        default=os.environ.get("KIWI_GIST_ID", ""),
        help="Private GitHub Gist ID for zero-port non-LAN 5G sync (env: KIWI_GIST_ID)",
    )
    parser.add_argument(
        "--gist-token",
        default=os.environ.get("KIWI_GIST_TOKEN", ""),
        help="GitHub PAT with gist scope only (env: KIWI_GIST_TOKEN)",
    )
    parser.add_argument(
        "--push-url",
        default=os.environ.get("KIWI_PUSH_URL", ""),
        help="Optional Cloudflare Worker HTTPS URL to push updates to (env: KIWI_PUSH_URL)",
    )
    parser.add_argument("--interval", type=int, default=180, help="Cloud push interval in seconds (default: 180)")
    parser.add_argument("--agy-5h-cap", type=int, default=1200)
    parser.add_argument("--agy-7d-cap", type=int, default=6000)
    args = parser.parse_args()

    # Step 1: Zero-arg default — automatically detect & install official Antigravity CLI (`agy`)
    auto_install = (not args.skip_install) or args.auto_install_agy
    agy_path = ensure_antigravity_cli_installed(
        auto_install=auto_install,
        force_reinstall=args.reinstall_agy,
    )
    if args.install_only:
        sys.exit(0 if agy_path else 1)

    # Step 2: Fail fast if E2E encryption is requested without `cryptography`
    e2e_key = args.e2e_key.strip()
    if e2e_key:
        try:
            from cryptography.hazmat.primitives.ciphers.aead import AESGCM  # type: ignore  # noqa: F401
        except ImportError:
            print(
                "[KIWI Error] 已指定 --e2e-key，但当前 Python 环境未安装 `cryptography`。\n"
                "             请运行 `pip install cryptography` 后重试，或移除 --e2e-key 参数。",
                file=sys.stderr,
            )
            sys.exit(1)

    # Step 3: Validate & normalize relay arguments
    gist_id = _clean_gist_id(args.gist_id)
    gist_token = _clean_bearer_token(args.gist_token)
    push_url = args.push_url.strip()
    worker_token = _clean_bearer_token(args.auth_token)

    gist_enabled = bool(gist_id and gist_token)
    if bool(gist_id) != bool(gist_token):
        print(
            "[KIWI Gist Relay] 警告: 启用私有 Gist 同步必须同时提供 --gist-id 与 --gist-token（当前已跳过 Gist 推送）。",
            file=sys.stderr,
        )

    has_cloud_relay = bool(gist_enabled or push_url)
    host_explicit = args.host is not None
    port_explicit = args.port is not None
    run_http = should_start_http_server(
        has_cloud_relay, args.serve_http, host_explicit, port_explicit, args.enable_write
    )
    bind_host = args.host if host_explicit else "0.0.0.0"
    bind_port = args.port if port_explicit else 8765

    def relay_loop() -> None:
        while True:
            try:
                run_relay_once(
                    args.agy_5h_cap,
                    args.agy_7d_cap,
                    e2e_key,
                    gist_id if gist_enabled else "",
                    gist_token if gist_enabled else "",
                    push_url,
                    worker_token,
                )
            except Exception as exc:
                print(f"[KIWI Relay Error] {exc}", file=sys.stderr)
            time.sleep(max(30, args.interval))

    if not run_http:
        print("=" * 68)
        print("  KIWI Real AI Quota Bridge & Secure Remote Relay Running!")
        print(f"  Antigravity CLI(agy): {'DETECTED (' + agy_path + ')' if agy_path else 'NOT INSTALLED (fallback mode)'}")
        if gist_enabled:
            print(f"  Non-LAN 5G Gist URL : gist://{gist_id}")
        if push_url:
            print(f"  Non-LAN Worker URL  : {push_url}")
        print("  Local HTTP Server   : DISABLED (zero-port push-only mode; pass --serve-http to enable)")
        print(f"  AES-256-GCM E2E     : {'ENABLED' if e2e_key else 'OFF'}")
        print("=" * 68)
        try:
            relay_loop()
        except KeyboardInterrupt:
            print("\nStopped KIWI Quota Bridge.")
        return

    effective_token, auto_generated, allow_write = resolve_runtime_security(
        bind_host, args.auth_token, args.enable_write
    )
    QuotaBridgeHandler.agy_5h_cap = args.agy_5h_cap
    QuotaBridgeHandler.agy_7d_cap = args.agy_7d_cap
    QuotaBridgeHandler.auth_token = effective_token
    QuotaBridgeHandler.e2e_key = e2e_key
    QuotaBridgeHandler.enable_write = allow_write

    try:
        server = KIWIHTTPServer((bind_host, bind_port), QuotaBridgeHandler)
    except OSError as exc:
        print(
            f"[KIWI Bridge] 无法绑定监听地址 {bind_host}:{bind_port} ({exc})。\n"
            f"              端口可能已被占用，可尝试通过 `--port {bind_port + 1}` 指定其他端口。",
            file=sys.stderr,
        )
        sys.exit(1)

    if has_cloud_relay:
        threading.Thread(target=relay_loop, daemon=True).start()

    is_loopback_only = bind_host in LOOPBACK_HOSTS
    display_host = (
        bind_host
        if is_loopback_only
        else (detect_lan_ip() if bind_host in ("0.0.0.0", "::", "") else bind_host)
    )
    host_for_url = f"[{display_host}]" if ":" in display_host else display_host

    print("=" * 68)
    print("  KIWI Real AI Quota Bridge & Secure Remote Relay Running!")
    print(f"  Antigravity CLI(agy): {'DETECTED (' + agy_path + ')' if agy_path else 'NOT INSTALLED (fallback mode)'}")
    if gist_enabled:
        print(f"  Non-LAN 5G Gist URL : gist://{gist_id}")
    if push_url:
        print(f"  Non-LAN Worker URL  : {push_url}")
    if is_loopback_only:
        print(f"  Local Loopback URL  : http://{host_for_url}:{bind_port}/api/v1/quota (127.0.0.1 only)")
    else:
        print(f"  Local LAN Bridge URL: http://{host_for_url}:{bind_port}/api/v1/quota (listening on {bind_host}:{bind_port})")
    if auto_generated:
        print(f"  Pairing Bearer Token: {effective_token}  (auto-generated; paste into KIWI)")
    else:
        print(f"  Bearer Auth         : {'ENABLED' if effective_token else 'OFF (loopback only)'}")
    print(f"  POST Write Override : {'ENABLED' if allow_write else 'DISABLED (read-only)'}")
    print(f"  AES-256-GCM E2E     : {'ENABLED' if e2e_key else 'OFF'}")
    print("=" * 68)

    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped KIWI Quota Bridge.")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
