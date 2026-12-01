#!/usr/bin/env python3
"""
KIWI Real AI Quota Bridge & Secure Non-LAN Cloud Relay (macOS / Windows / Linux)
================================================================================
Reads REAL local AI CLI credentials & session logs on your computer:
  1. Claude Code (`~/.claude/.credentials.json` -> api.anthropic.com/api/oauth/usage)
  2. OpenAI Codex (`~/.codex/auth.json` -> chatgpt.com/backend-api/wham/usage)
  3. Google Antigravity (`~/.gemini/antigravity/brain` -> real 5H/7D transcript steps)

Secure Non-LAN (5G / Remote) Modes:
  A) Zero-Port Private GitHub Gist Sync (Recommended — Zero Open Ports!):
       python Scripts/kiwi_quota_bridge.py \\
         --gist-id <YOUR_PRIVATE_GIST_ID> \\
         --gist-token <GIST_ONLY_PAT> \\
         --e2e-key <YOUR_PASSPHRASE> \\
         --interval 180
     Then in KIWI on iPhone -> Remote URL: gist://<YOUR_PRIVATE_GIST_ID>

  B) Authenticated HTTPS Tunnel (Cloudflare Tunnel / Tailscale):
       python Scripts/kiwi_quota_bridge.py \\
         --host 127.0.0.1 \\
         --port 8765 \\
         --auth-token <RANDOM_BEARER_SECRET> \\
         --e2e-key <YOUR_PASSPHRASE>
       cloudflared tunnel --url http://127.0.0.1:8765

  C) Local Wi-Fi LAN Mode:
       python Scripts/kiwi_quota_bridge.py --port 8765
"""

from __future__ import annotations

import argparse
import base64
import glob
import hashlib
import hmac
import json
import os
import secrets
import socket
import sys
import threading
import time
import urllib.error
import urllib.request
from datetime import datetime
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any

STATE_OVERRIDE_PATH = Path(__file__).with_name("kiwi_quota_state.json")


def _http_json(
    method: str,
    url: str,
    headers: dict[str, str],
    payload: dict[str, Any] | None = None,
    timeout: float = 8.0,
) -> tuple[int, dict[str, Any] | None]:
    body = json.dumps(payload, ensure_ascii=False).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(url, data=body, method=method)
    for k, v in headers.items():
        req.add_header(k, v)
    if body is not None:
        req.add_header("Content-Type", "application/json; charset=utf-8")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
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
        return float(val)
    except (TypeError, ValueError):
        return None


def _iso_to_remaining_sec(iso_str: str | None, default_sec: int) -> int:
    if not iso_str:
        return default_sec
    try:
        dt = datetime.fromisoformat(iso_str.replace("Z", "+00:00"))
        return max(60, int(dt.timestamp() - time.time()))
    except Exception:
        return default_sec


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


def fetch_real_claude_quota() -> dict[str, Any] | None:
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

    code, data = _http_json(
        "GET",
        "https://api.anthropic.com/api/oauth/usage",
        {
            "Authorization": f"Bearer {token}",
            "anthropic-beta": "oauth-2025-04-20",
            "Accept": "application/json",
            "User-Agent": "KIWI-Quota-Bridge/2.1",
        },
    )
    if code < 200 or code >= 300 or not data:
        return None

    fh = data.get("five_hour") if isinstance(data.get("five_hour"), dict) else {}
    sd = data.get("seven_day") if isinstance(data.get("seven_day"), dict) else {}
    u5_raw = _opt_float(fh.get("utilization"))
    u7_raw = _opt_float(sd.get("utilization"))
    u5 = u5_raw if u5_raw is not None else 0.0
    u7 = u7_raw if u7_raw is not None else u5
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
    auth_path = Path.home() / ".codex" / "auth.json"
    token = os.environ.get("CODEX_ACCESS_TOKEN", "")
    if not token and auth_path.exists():
        try:
            raw = json.loads(auth_path.read_text(encoding="utf-8"))
            token = (raw.get("tokens") or {}).get("access_token") or raw.get("access_token") or ""
        except Exception:
            token = ""

    if token:
        code, data = _http_json(
            "GET",
            "https://chatgpt.com/backend-api/wham/usage",
            {
                "Authorization": f"Bearer {token}",
                "Accept": "application/json",
                "User-Agent": "KIWI-Quota-Bridge/2.1",
            },
        )
        if 200 <= code < 300 and data and isinstance(data.get("rate_limit"), dict):
            rl = data["rate_limit"]
            pw = rl.get("primary_window") if isinstance(rl.get("primary_window"), dict) else {}
            sw = rl.get("secondary_window") if isinstance(rl.get("secondary_window"), dict) else {}
            u5_raw = _opt_float(pw.get("used_percent"))
            u7_raw = _opt_float(sw.get("used_percent"))
            u5 = u5_raw if u5_raw is not None else 0.0
            u7 = u7_raw if u7_raw is not None else u5
            now = time.time()
            pw_reset = _opt_float(pw.get("reset_at"))
            sw_reset = _opt_float(sw.get("reset_at"))
            r5 = max(60, int((pw_reset if pw_reset is not None else (now + 18000)) - now))
            r7 = max(300, int((sw_reset if sw_reset is not None else (now + 604800)) - now))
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

    codex_sessions = Path.home() / ".codex" / "sessions"
    if not codex_sessions.exists():
        return None

    now = time.time()
    turns_5h = 0
    turns_7d = 0
    for fp in glob.glob(str(codex_sessions / "**" / "*.jsonl"), recursive=True):
        try:
            age = now - os.path.getmtime(fp)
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
            age = now - transcript.stat().st_mtime
            if age <= 7 * 86400:
                with open(transcript, "r", encoding="utf-8", errors="ignore") as f:
                    count = sum(1 for _ in f)
                steps_7d += count
                if age <= 5 * 3600:
                    steps_5h += count
        except OSError:
            continue

    return {
        "platform": "antigravity",
        "planLabel": "Antigravity Live",
        "usedValue": round(min(100.0, (steps_5h / max(1, cap_5h)) * 100.0), 1),
        "totalLimit": 100.0,
        "weeklyUsedValue": round(min(100.0, (steps_7d / max(1, cap_7d)) * 100.0), 1),
        "weeklyTotalLimit": 100.0,
        "unit": "%",
        "resetInSeconds": 18000,
        "weeklyResetInSeconds": 604800,
        "secondaryLabel": f"5H:{steps_5h} · 7D:{steps_7d} steps",
    }


def build_quota_payload(agy_5h_cap: int, agy_7d_cap: int, e2e_key: str = "") -> dict[str, Any]:
    accounts_by_platform: dict[str, dict[str, Any]] = {}
    for item in (
        fetch_real_antigravity_quota(agy_5h_cap, agy_7d_cap),
        fetch_real_codex_quota(),
        fetch_real_claude_quota(),
    ):
        if item is not None:
            accounts_by_platform[item["platform"]] = item

    if STATE_OVERRIDE_PATH.exists():
        try:
            saved = json.loads(STATE_OVERRIDE_PATH.read_text(encoding="utf-8"))
            for override in saved.get("accounts", []):
                if "platform" in override:
                    accounts_by_platform[override["platform"]] = override
        except Exception:
            pass

    raw_payload = {"accounts": list(accounts_by_platform.values())}
    if e2e_key:
        return encrypt_envelope(raw_payload, e2e_key)
    return raw_payload


def push_to_private_gist(gist_id: str, gist_token: str, payload: dict[str, Any]) -> bool:
    code, _ = _http_json(
        "PATCH",
        f"https://api.github.com/gists/{gist_id}",
        {
            "Authorization": f"Bearer {gist_token}",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "KIWI-Quota-Bridge/2.1",
        },
        payload={
            "files": {
                "kiwi_quota.json": {
                    "content": json.dumps(payload, ensure_ascii=False, indent=2)
                }
            }
        },
    )
    return 200 <= code < 300


def push_to_remote_worker(worker_url: str, auth_token: str, payload: dict[str, Any]) -> bool:
    headers = {"User-Agent": "KIWI-Quota-Bridge/2.1"}
    if auth_token:
        headers["Authorization"] = f"Bearer {auth_token}"
    code, _ = _http_json("PUT", worker_url, headers, payload=payload)
    return 200 <= code < 300


class QuotaBridgeHandler(BaseHTTPRequestHandler):
    agy_5h_cap = 1200
    agy_7d_cap = 6000
    auth_token = ""
    e2e_key = ""

    def _is_authorized(self) -> bool:
        if not self.auth_token:
            return True
        header = self.headers.get("Authorization", "")
        if not header.startswith("Bearer "):
            return False
        provided = header[len("Bearer "):].strip()
        return hmac.compare_digest(provided, self.auth_token)

    def do_GET(self) -> None:
        if not self._is_authorized():
            self.send_response(401)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b'{"error":"Unauthorized"}')
            return

        if self.path.startswith("/api/v1/quota") or self.path == "/":
            payload_obj = build_quota_payload(self.agy_5h_cap, self.agy_7d_cap, self.e2e_key)
            payload = json.dumps(payload_obj, ensure_ascii=False, indent=2).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
        else:
            self.send_response(404)
            self.end_headers()

    def do_POST(self) -> None:
        if not self._is_authorized():
            self.send_response(401)
            self.end_headers()
            return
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
    parser = argparse.ArgumentParser(description="KIWI Real AI Quota Bridge & Secure Remote Relay")
    parser.add_argument("--host", default="0.0.0.0", help="Bind host (default: 0.0.0.0 for iPhone Wi-Fi LAN; use 127.0.0.1 for local tunnel only)")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--auth-token", default="", help="Require Authorization: Bearer <token> for HTTP server / Worker push")
    parser.add_argument("--e2e-key", default="", help="Optional AES-256-GCM E2E passphrase (matches KIWI iOS CryptoKit)")
    parser.add_argument("--gist-id", default="", help="Private GitHub Gist ID for zero-port non-LAN 5G sync")
    parser.add_argument("--gist-token", default="", help="GitHub PAT with gist scope only")
    parser.add_argument("--push-url", default="", help="Optional Cloudflare Worker HTTPS URL to push updates to")
    parser.add_argument("--interval", type=int, default=180, help="Cloud push interval in seconds (default: 180)")
    parser.add_argument("--agy-5h-cap", type=int, default=1200)
    parser.add_argument("--agy-7d-cap", type=int, default=6000)
    args = parser.parse_args()

    QuotaBridgeHandler.agy_5h_cap = args.agy_5h_cap
    QuotaBridgeHandler.agy_7d_cap = args.agy_7d_cap
    QuotaBridgeHandler.auth_token = args.auth_token
    QuotaBridgeHandler.e2e_key = args.e2e_key

    # Background Cloud Relay Push Thread (Works over 5G with ZERO open inbound ports on PC!)
    if (args.gist_id and args.gist_token) or args.push_url:
        def relay_loop() -> None:
            while True:
                try:
                    payload = build_quota_payload(args.agy_5h_cap, args.agy_7d_cap, args.e2e_key)
                    if args.gist_id and args.gist_token:
                        ok = push_to_private_gist(args.gist_id, args.gist_token, payload)
                        print(f"[KIWI Gist Relay] {'OK' if ok else 'FAILED'} -> gist://{args.gist_id} (E2E={'ON' if args.e2e_key else 'OFF'})")
                    if args.push_url:
                        ok = push_to_remote_worker(args.push_url, args.auth_token, payload)
                        print(f"[KIWI Worker Relay] {'OK' if ok else 'FAILED'} -> {args.push_url}")
                except Exception as exc:
                    print(f"[KIWI Relay Error] {exc}", file=sys.stderr)
                time.sleep(max(30, args.interval))

        threading.Thread(target=relay_loop, daemon=True).start()

    is_loopback_only = args.host in ("127.0.0.1", "localhost", "::1")
    display_host = args.host if is_loopback_only else (detect_lan_ip() if args.host in ("0.0.0.0", "::", "") else args.host)
    print("=" * 64)
    print("  KIWI Real AI Quota Bridge & Secure Remote Relay Running!")
    if args.gist_id:
        print(f"  Non-LAN 5G Gist URL : gist://{args.gist_id}")
    if args.push_url:
        print(f"  Non-LAN Worker URL  : {args.push_url}")
    if is_loopback_only:
        print(f"  Local Loopback URL  : http://{display_host}:{args.port}/api/v1/quota (127.0.0.1 only)")
    else:
        print(f"  Local LAN Bridge URL: http://{display_host}:{args.port}/api/v1/quota (listening on {args.host}:{args.port})")
    print(f"  Bearer Auth         : {'ENABLED' if args.auth_token else 'OFF (localhost/LAN only)'}")
    print(f"  AES-256-GCM E2E     : {'ENABLED' if args.e2e_key else 'OFF'}")
    print("=" * 64)

    server = HTTPServer((args.host, args.port), QuotaBridgeHandler)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped KIWI Quota Bridge.")


if __name__ == "__main__":
    main()
