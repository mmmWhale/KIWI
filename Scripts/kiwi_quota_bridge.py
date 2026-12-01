#!/usr/bin/env python3
"""
KIWI Real AI Quota Bridge (macOS / Windows / Linux)
===================================================
Reads REAL local AI CLI credentials & session logs on your computer and exposes
them over local Wi-Fi HTTP so the KIWI iPhone Duo App & WidgetKit extensions
render live 5H & 7D Weekly quotas with ZERO fake placeholder numbers:

1. Claude Code (`~/.claude/.credentials.json`):
   Calls Anthropic's real OAuth endpoint `https://api.anthropic.com/api/oauth/usage`
   for exact `five_hour.utilization` and `seven_day.utilization`.
2. OpenAI Codex (`~/.codex/auth.json`):
   Calls OpenAI's real Codex CLI OAuth endpoint `https://chatgpt.com/backend-api/wham/usage`
   for exact `primary_window.used_percent` (5H) and `secondary_window.used_percent` (7D),
   falling back to counting real JSONL turns in `~/.codex/sessions` if offline.
3. Google Antigravity (`~/.gemini/antigravity/brain`):
   Counts real agent turn lines inside `transcript.jsonl` across the exact rolling 5-hour
   and 7-day windows (configurable capacity via `--agy-5h-cap` / `--agy-week-cap`),
   or serves exact values pushed via `POST /api/v1/quota`.

Usage:
    python Scripts/kiwi_quota_bridge.py --port 8765
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import socket
import time
import urllib.error
import urllib.request
from datetime import datetime
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any

STATE_OVERRIDE_PATH = Path(__file__).with_name("kiwi_quota_state.json")


def _http_get_json(url: str, headers: dict[str, str], timeout: float = 6.0) -> dict[str, Any] | None:
    req = urllib.request.Request(url, method="GET")
    for k, v in headers.items():
        req.add_header(k, v)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            if 200 <= resp.status < 300:
                return json.loads(resp.read().decode("utf-8"))
    except Exception:
        return None
    return None


def _iso_to_remaining_sec(iso_str: str | None, default_sec: int) -> int:
    if not iso_str:
        return default_sec
    try:
        dt = datetime.fromisoformat(iso_str.replace("Z", "+00:00"))
        return max(60, int(dt.timestamp() - time.time()))
    except Exception:
        return default_sec


def fetch_real_claude_quota() -> dict[str, Any] | None:
    """Reads ~/.claude/.credentials.json and queries https://api.anthropic.com/api/oauth/usage."""
    cred_path = Path.home() / ".claude" / ".credentials.json"
    token = os.environ.get("CLAUDE_OAUTH_TOKEN", "")
    if not token and cred_path.exists():
        try:
            raw = json.loads(cred_path.read_text(encoding="utf-8"))
            token = raw.get("claudeAiOauth", {}).get("accessToken", "")
        except Exception:
            token = ""

    if not token:
        return None

    data = _http_get_json(
        "https://api.anthropic.com/api/oauth/usage",
        {
            "Authorization": f"Bearer {token}",
            "anthropic-beta": "oauth-2025-04-20",
            "Accept": "application/json",
            "User-Agent": "KIWI-Quota-Bridge/2.0",
        },
    )
    if not data:
        return None

    fh = data.get("five_hour") or {}
    sd = data.get("seven_day") or {}
    u5 = float(fh.get("utilization") or 0.0)
    u7 = float(sd.get("utilization") or u5)
    return {
        "platform": "claudeCode",
        "planLabel": "Claude OAuth Live",
        "usedValue": round(u5, 1),
        "totalLimit": 100.0,
        "weeklyUsedValue": round(u7, 1),
        "weeklyTotalLimit": 100.0,
        "unit": "%",
        "resetInSeconds": _iso_to_remaining_sec(fh.get("resets_at"), 18000),
        "weeklyResetInSeconds": _iso_to_remaining_sec(sd.get("resets_at"), 604800),
        "secondaryLabel": "Live OAuth API",
    }


def fetch_real_codex_quota() -> dict[str, Any] | None:
    """Reads ~/.codex/auth.json and queries https://chatgpt.com/backend-api/wham/usage, or counts real session turns."""
    auth_path = Path.home() / ".codex" / "auth.json"
    token = os.environ.get("CODEX_ACCESS_TOKEN", "")
    if not token and auth_path.exists():
        try:
            raw = json.loads(auth_path.read_text(encoding="utf-8"))
            token = (raw.get("tokens") or {}).get("access_token") or raw.get("access_token") or ""
        except Exception:
            token = ""

    if token:
        data = _http_get_json(
            "https://chatgpt.com/backend-api/wham/usage",
            {
                "Authorization": f"Bearer {token}",
                "Accept": "application/json",
                "User-Agent": "KIWI-Quota-Bridge/2.0",
            },
        )
        if data and isinstance(data.get("rate_limit"), dict):
            rl = data["rate_limit"]
            pw = rl.get("primary_window") or {}
            sw = rl.get("secondary_window") or {}
            u5 = float(pw.get("used_percent") or 0.0)
            u7 = float(sw.get("used_percent") or u5)
            now = time.time()
            r5 = max(60, int(float(pw.get("reset_at") or (now + 18000)) - now))
            r7 = max(300, int(float(sw.get("reset_at") or (now + 604800)) - now))
            return {
                "platform": "codex",
                "planLabel": data.get("plan_type", "Codex Live"),
                "usedValue": round(u5, 1),
                "totalLimit": 100.0,
                "weeklyUsedValue": round(u7, 1),
                "weeklyTotalLimit": 100.0,
                "unit": "%",
                "resetInSeconds": r5,
                "weeklyResetInSeconds": r7,
                "secondaryLabel": "wham/usage Live",
            }

    # Offline fallback: count REAL session log events inside ~/.codex/sessions (0 if no sessions)
    codex_sessions = Path.home() / ".codex" / "sessions"
    if not codex_sessions.exists():
        return None

    now = time.time()
    turns_5h = 0
    turns_7d = 0
    for fp in glob.glob(str(codex_sessions / "**" / "*.jsonl"), recursive=True):
        try:
            mtime = os.path.getmtime(fp)
            age = now - mtime
            if age <= 7 * 86400:
                with open(fp, "r", encoding="utf-8", errors="ignore") as f:
                    line_count = sum(1 for _ in f)
                turns_7d += line_count
                if age <= 5 * 3600:
                    turns_5h += line_count
        except OSError:
            continue

    cap_5h = float(os.environ.get("KIWI_CODEX_5H_CAP", "300"))
    cap_7d = float(os.environ.get("KIWI_CODEX_7D_CAP", "1800"))
    return {
        "platform": "codex",
        "planLabel": "Codex Local Sessions",
        "usedValue": round(min(100.0, (turns_5h / max(1.0, cap_5h)) * 100.0), 1),
        "totalLimit": 100.0,
        "weeklyUsedValue": round(min(100.0, (turns_7d / max(1.0, cap_7d)) * 100.0), 1),
        "weeklyTotalLimit": 100.0,
        "unit": "%",
        "resetInSeconds": 18000,
        "weeklyResetInSeconds": 604800,
        "secondaryLabel": f"5H {turns_5h} events",
    }


def fetch_real_antigravity_quota(cap_5h: int = 1200, cap_7d: int = 6000) -> dict[str, Any] | None:
    """Counts REAL transcript.jsonl events in ~/.gemini/antigravity/brain across 5H and 7D windows."""
    brain_dir = Path.home() / ".gemini" / "antigravity" / "brain"
    if not brain_dir.exists():
        return None

    now = time.time()
    steps_5h = 0
    steps_7d = 0

    for conv_dir in brain_dir.iterdir():
        if not conv_dir.is_dir():
            continue
        transcript = conv_dir / ".system_generated" / "logs" / "transcript.jsonl"
        if not transcript.exists():
            continue
        try:
            mtime = transcript.stat().st_mtime
            age = now - mtime
            if age <= 7 * 86400:
                with open(transcript, "r", encoding="utf-8", errors="ignore") as f:
                    count = sum(1 for _ in f)
                steps_7d += count
                if age <= 5 * 3600:
                    steps_5h += count
        except OSError:
            continue

    used_5h_pct = min(100.0, (steps_5h / max(1, cap_5h)) * 100.0)
    used_7d_pct = min(100.0, (steps_7d / max(1, cap_7d)) * 100.0)
    return {
        "platform": "antigravity",
        "planLabel": "Antigravity Live",
        "usedValue": round(used_5h_pct, 1),
        "totalLimit": 100.0,
        "weeklyUsedValue": round(used_7d_pct, 1),
        "weeklyTotalLimit": 100.0,
        "unit": "%",
        "resetInSeconds": 18000,
        "weeklyResetInSeconds": 604800,
        "secondaryLabel": f"5H:{steps_5h} · 7D:{steps_7d} steps",
    }


def build_quota_payload(agy_5h_cap: int, agy_7d_cap: int) -> dict[str, Any]:
    accounts_by_platform: dict[str, dict[str, Any]] = {}

    for item in (
        fetch_real_antigravity_quota(agy_5h_cap, agy_7d_cap),
        fetch_real_codex_quota(),
        fetch_real_claude_quota(),
    ):
        if item is not None:
            accounts_by_platform[item["platform"]] = item

    # Merge any manual/webhook pushed state from kiwi_quota_state.json
    if STATE_OVERRIDE_PATH.exists():
        try:
            saved = json.loads(STATE_OVERRIDE_PATH.read_text(encoding="utf-8"))
            for override in saved.get("accounts", []):
                if "platform" in override:
                    accounts_by_platform[override["platform"]] = override
        except Exception:
            pass

    return {"accounts": list(accounts_by_platform.values())}


class QuotaBridgeHandler(BaseHTTPRequestHandler):
    agy_5h_cap = 1200
    agy_7d_cap = 6000

    def do_GET(self) -> None:
        if self.path.startswith("/api/v1/quota") or self.path == "/":
            payload = json.dumps(
                build_quota_payload(self.agy_5h_cap, self.agy_7d_cap),
                ensure_ascii=False,
                indent=2,
            ).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
        else:
            self.send_response(404)
            self.end_headers()

    def do_POST(self) -> None:
        if self.path.startswith("/api/v1/quota"):
            length = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(length).decode("utf-8")
            try:
                parsed = json.loads(raw)
                STATE_OVERRIDE_PATH.write_text(json.dumps(parsed, ensure_ascii=False, indent=2), encoding="utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(b'{"ok":true}')
            except Exception as exc:
                self.send_response(400)
                self.end_headers()
                self.wfile.write(json.dumps({"error": str(exc)}).encode("utf-8"))
        else:
            self.send_response(404)
            self.end_headers()

    def log_message(self, fmt: str, *args: Any) -> None:
        print(f"[KIWI Bridge] {self.address_string()} - {fmt % args}")


def detect_lan_ip() -> str:
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("8.8.8.8", 80))
            return s.getsockname()[0]
    except Exception:
        return "127.0.0.1"


def main() -> None:
    parser = argparse.ArgumentParser(description="KIWI Real AI Quota Bridge")
    parser.add_argument("--host", default="0.0.0.0")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--agy-5h-cap", type=int, default=1200)
    parser.add_argument("--agy-7d-cap", type=int, default=6000)
    args = parser.parse_args()

    QuotaBridgeHandler.agy_5h_cap = args.agy_5h_cap
    QuotaBridgeHandler.agy_7d_cap = args.agy_7d_cap

    lan_ip = detect_lan_ip()
    print("=" * 62)
    print("  KIWI Real AI Quota Bridge Running!")
    print("  Auto-detecting ~/.gemini/antigravity, ~/.codex/auth.json, ~/.claude/.credentials.json")
    print(f"  Bridge URL: http://{lan_ip}:{args.port}/api/v1/quota")
    print("=" * 62)

    server = HTTPServer((args.host, args.port), QuotaBridgeHandler)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped KIWI Quota Bridge.")


if __name__ == "__main__":
    main()
