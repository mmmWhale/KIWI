#!/usr/bin/env python3
"""
KIWI Real AI Quota Bridge & Secure Non-LAN Cloud Relay (macOS / Windows / Linux)
================================================================================
Reads REAL local AI CLI credentials & session logs on your computer:
  1. Claude Code (`~/.claude/.credentials.json` -> api.anthropic.com/api/oauth/usage)
  2. OpenAI Codex (`~/.codex/auth.json` -> chatgpt.com/backend-api/wham/usage)
  3. Google Antigravity (`~/.gemini/antigravity/brain` -> real 5H/7D transcript steps)

Security Guarantees:
  - Non-loopback bindings (default `0.0.0.0`) ALWAYS require Bearer authentication:
    if `--auth-token` is omitted, a strong random pairing token is auto-generated
    and printed on startup.
  - Persistent override writes (`POST /api/v1/quota`) are DISABLED by default
    (read-only HTTP 403) unless `--enable-write` is explicitly specified.
  - Missing upstream windows are reported as `null` (NEVER copied from 5H usage),
    and every payload carries `sampledAt` + absolute `resetAt` / `weeklyResetAt`
    epoch timestamps so stale relays are accurately detected on iOS.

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

  C) Local Wi-Fi LAN Mode (Auto-generates Pairing Bearer Token):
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
LOOPBACK_HOSTS = {"127.0.0.1", "localhost", "::1"}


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


def _iso_to_epoch(iso_str: str | None) -> int | None:
    if not iso_str or not isinstance(iso_str, str):
        return None
    try:
        dt = datetime.fromisoformat(iso_str.replace("Z", "+00:00"))
        return int(dt.timestamp())
    except Exception:
        return None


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
    effective_token = auth_token.strip()
    auto_generated = False
    if not is_loopback and not effective_token:
        effective_token = secrets.token_urlsafe(24)
        auto_generated = True
    return effective_token, auto_generated, bool(enable_write)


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
            "User-Agent": "KIWI-Quota-Bridge/2.2",
        },
    )
    if code < 200 or code >= 300 or not data:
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
        "usedValue": round(u5, 1) if u5 is not None else None,
        "totalLimit": 100.0 if u5 is not None else None,
        "weeklyUsedValue": round(u7, 1) if u7 is not None else None,
        "weeklyTotalLimit": 100.0 if u7 is not None else None,
        "unit": "%",
        "sampledAt": now,
        "resetAt": r5_epoch,
        "weeklyResetAt": r7_epoch,
        "resetInSeconds": max(60, r5_epoch - now) if r5_epoch is not None else None,
        "weeklyResetInSeconds": max(300, r7_epoch - now) if r7_epoch is not None else None,
        "metricKind": "rollingWindow",
        "secondaryLabel": "Live OAuth API",
    }


CODEX_OAUTH_CLIENT_ID = "app_EMoamEEZ73f0CkXaXp7hrann"
_CODEX_REFRESH_LOCK = threading.Lock()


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
        if auth_path.exists():
            try:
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

        new_refresh = resp.get("refresh_token") if isinstance(resp.get("refresh_token"), str) and resp.get("refresh_token") else refresh_token
        new_id_token = resp.get("id_token") if isinstance(resp.get("id_token"), str) else None
        acct_id = _extract_codex_account_id(new_access)

        if auth_path.exists():
            try:
                updated_doc = dict(raw_doc)
                tokens_block = dict(updated_doc.get("tokens")) if isinstance(updated_doc.get("tokens"), dict) else {}
                tokens_block["access_token"] = new_access
                tokens_block["refresh_token"] = new_refresh
                if new_id_token:
                    tokens_block["id_token"] = new_id_token
                if acct_id and not tokens_block.get("account_id"):
                    tokens_block["account_id"] = acct_id
                updated_doc["tokens"] = tokens_block
                updated_doc["last_refresh"] = datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ")
                tmp_path = auth_path.with_suffix(".json.tmp")
                tmp_path.write_text(json.dumps(updated_doc, ensure_ascii=False, indent=2), encoding="utf-8")
                os.chmod(tmp_path, 0o600)
                tmp_path.replace(auth_path)
            except Exception:
                pass

        return new_access, acct_id


def fetch_real_codex_quota() -> dict[str, Any] | None:
    auth_path = Path.home() / ".codex" / "auth.json"
    token = os.environ.get("CODEX_ACCESS_TOKEN", "").strip()
    refresh_token = os.environ.get("CODEX_REFRESH_TOKEN", "").strip()
    account_id = ""
    raw_doc: dict[str, Any] = {}

    if not token and auth_path.exists():
        try:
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
            now = int(time.time())
            rl = data.get("rate_limit") if isinstance(data.get("rate_limit"), dict) else None
            if rl is None and isinstance(data.get("additional_rate_limits"), list):
                for item in data["additional_rate_limits"]:
                    if isinstance(item, dict) and isinstance(item.get("rate_limit"), dict):
                        rl = item["rate_limit"]
                        break
            if rl is not None:
                pw = rl.get("primary_window") if isinstance(rl.get("primary_window"), dict) else {}
                sw = rl.get("secondary_window") if isinstance(rl.get("secondary_window"), dict) else {}
                u_pw = _opt_float(pw.get("used_percent"))
                u_sw = _opt_float(sw.get("used_percent"))
                pw_win_sec = _opt_float(pw.get("limit_window_seconds")) or 0

                def _win_reset(w: dict[str, Any]) -> int | None:
                    r_at = _opt_float(w.get("reset_at"))
                    if r_at is not None and r_at > 0:
                        return int(r_at)
                    r_after = _opt_float(w.get("reset_after_seconds"))
                    if r_after is not None and r_after > 0:
                        return int(now + r_after)
                    return None

                if u_pw is not None and u_sw is None and pw_win_sec >= 86400:
                    u5, u7 = None, u_pw
                    r5_epoch, r7_epoch = None, _win_reset(pw)
                else:
                    u5, u7 = u_pw, u_sw
                    r5_epoch, r7_epoch = _win_reset(pw), _win_reset(sw)

                if u5 is not None or u7 is not None:
                    plan_raw = data.get("plan_type")
                    plan_label = f"Codex {plan_raw.capitalize()}" if isinstance(plan_raw, str) and plan_raw else "Codex Live"
                    return {
                        "platform": "codex",
                        "planLabel": plan_label,
                        "usedValue": round(u5, 1) if u5 is not None else None,
                        "totalLimit": 100.0 if u5 is not None else None,
                        "weeklyUsedValue": round(u7, 1) if u7 is not None else None,
                        "weeklyTotalLimit": 100.0 if u7 is not None else None,
                        "unit": "%",
                        "sampledAt": now,
                        "resetAt": r5_epoch,
                        "weeklyResetAt": r7_epoch,
                        "resetInSeconds": max(60, r5_epoch - now) if r5_epoch is not None else None,
                        "weeklyResetInSeconds": max(300, r7_epoch - now) if r7_epoch is not None else None,
                        "metricKind": "rollingWindow",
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

    now_i = int(now)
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
        "sampledAt": now_i,
        "resetAt": now_i + 18000,
        "weeklyResetAt": now_i + 604800,
        "resetInSeconds": 18000,
        "weeklyResetInSeconds": 604800,
        "metricKind": "rollingWindow",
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

    now_i = int(now)
    return {
        "platform": "antigravity",
        "planLabel": "Antigravity Live",
        "usedValue": round(min(100.0, (steps_5h / max(1, cap_5h)) * 100.0), 1),
        "totalLimit": 100.0,
        "weeklyUsedValue": round(min(100.0, (steps_7d / max(1, cap_7d)) * 100.0), 1),
        "weeklyTotalLimit": 100.0,
        "unit": "%",
        "sampledAt": now_i,
        "resetAt": now_i + 18000,
        "weeklyResetAt": now_i + 604800,
        "resetInSeconds": 18000,
        "weeklyResetInSeconds": 604800,
        "metricKind": "rollingWindow",
        "secondaryLabel": f"5H:{steps_5h} · 7D:{steps_7d} steps",
    }


def build_quota_payload(agy_5h_cap: int, agy_7d_cap: int, e2e_key: str = "") -> dict[str, Any]:
    now_i = int(time.time())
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
            file_mtime = int(STATE_OVERRIDE_PATH.stat().st_mtime)
            saved = json.loads(STATE_OVERRIDE_PATH.read_text(encoding="utf-8"))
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
    item_epochs = [
        ts for item in account_list
        if (ts := _positive_epoch(item.get("sampledAt"))) is not None
    ]
    # Derive top-level `sampledAt` from actual item sample epochs so stale override files
    # NEVER get re-stamped with `now_i` on subsequent reads!
    payload_sampled_at = max(item_epochs) if item_epochs else now_i
    raw_payload = {
        "sampledAt": payload_sampled_at,
        "accounts": account_list,
    }
    if e2e_key:
        return encrypt_envelope(raw_payload, e2e_key)
    return raw_payload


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
            "User-Agent": "KIWI-Quota-Bridge/2.3",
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
    headers = {"User-Agent": "KIWI-Quota-Bridge/2.2"}
    if auth_token:
        headers["Authorization"] = f"Bearer {auth_token}"
    code, _ = _http_json("PUT", worker_url, headers, payload=payload)
    return 200 <= code < 300


class QuotaBridgeHandler(BaseHTTPRequestHandler):
    agy_5h_cap = 1200
    agy_7d_cap = 6000
    auth_token = ""
    e2e_key = ""
    enable_write = False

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

        if self.path == "/api/v1/quota" or self.path == "/":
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
        if not self.enable_write:
            self.send_response(403)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b'{"error":"Write endpoint disabled (start with --enable-write to allow overrides)"}')
            return
        if not self._is_authorized():
            self.send_response(401)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b'{"error":"Unauthorized"}')
            return
        if self.path == "/api/v1/quota":
            length = int(self.headers.get("Content-Length", "0"))
            if length <= 0 or length > 65536:
                self.send_response(413 if length > 65536 else 400)
                self.end_headers()
                return
            raw = self.rfile.read(length).decode("utf-8", errors="strict")
            try:
                parsed = json.loads(raw)
                if not isinstance(parsed, dict) or not isinstance(parsed.get("accounts"), list):
                    raise ValueError("Payload must be a JSON object containing an 'accounts' array")
                write_ts = _positive_epoch(parsed.get("sampledAt")) or int(time.time())
                normalized_accounts: list[dict[str, Any]] = []
                for acct in parsed["accounts"]:
                    if isinstance(acct, dict):
                        acct_copy = dict(acct)
                        acct_ts = _positive_epoch(acct_copy.get("sampledAt"))
                        acct_copy["sampledAt"] = acct_ts if acct_ts is not None else write_ts
                        normalized_accounts.append(acct_copy)
                normalized_payload = dict(parsed)
                normalized_payload["sampledAt"] = write_ts
                normalized_payload["accounts"] = normalized_accounts
                STATE_OVERRIDE_PATH.write_text(json.dumps(normalized_payload, ensure_ascii=False, indent=2), encoding="utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(b'{"ok":true}')
            except Exception as exc:
                self.send_response(400)
                self.send_header("Content-Type", "application/json")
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
    parser.add_argument("--host", default="0.0.0.0", help="Bind host (default: 0.0.0.0 for LAN with auto-generated Bearer token; use 127.0.0.1 for local tunnel)")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--auth-token", default="", help="Bearer token (auto-generated automatically when binding to non-loopback hosts if omitted)")
    parser.add_argument("--enable-write", action="store_true", help="Explicitly enable authenticated POST /api/v1/quota local override writes (disabled by default)")
    parser.add_argument("--e2e-key", default="", help="Optional AES-256-GCM E2E passphrase (matches KIWI iOS CryptoKit)")
    parser.add_argument("--gist-id", default="", help="Private GitHub Gist ID for zero-port non-LAN 5G sync")
    parser.add_argument("--gist-token", default="", help="GitHub PAT with gist scope only")
    parser.add_argument("--push-url", default="", help="Optional Cloudflare Worker HTTPS URL to push updates to")
    parser.add_argument("--interval", type=int, default=180, help="Cloud push interval in seconds (default: 180)")
    parser.add_argument("--agy-5h-cap", type=int, default=1200)
    parser.add_argument("--agy-7d-cap", type=int, default=6000)
    args = parser.parse_args()

    effective_token, auto_generated, allow_write = resolve_runtime_security(
        args.host, args.auth_token, args.enable_write
    )

    QuotaBridgeHandler.agy_5h_cap = args.agy_5h_cap
    QuotaBridgeHandler.agy_7d_cap = args.agy_7d_cap
    QuotaBridgeHandler.auth_token = effective_token
    QuotaBridgeHandler.e2e_key = args.e2e_key
    QuotaBridgeHandler.enable_write = allow_write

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

    is_loopback_only = args.host in LOOPBACK_HOSTS
    display_host = args.host if is_loopback_only else (detect_lan_ip() if args.host in ("0.0.0.0", "::", "") else args.host)
    print("=" * 68)
    print("  KIWI Real AI Quota Bridge & Secure Remote Relay Running!")
    if args.gist_id:
        print(f"  Non-LAN 5G Gist URL : gist://{args.gist_id}")
    if args.push_url:
        print(f"  Non-LAN Worker URL  : {args.push_url}")
    if is_loopback_only:
        print(f"  Local Loopback URL  : http://{display_host}:{args.port}/api/v1/quota (127.0.0.1 only)")
    else:
        print(f"  Local LAN Bridge URL: http://{display_host}:{args.port}/api/v1/quota (listening on {args.host}:{args.port})")
    if auto_generated:
        print(f"  Pairing Bearer Token: {effective_token}  (auto-generated; paste into KIWI)")
    else:
        print(f"  Bearer Auth         : {'ENABLED' if effective_token else 'OFF (loopback only)'}")
    print(f"  POST Write Override : {'ENABLED' if allow_write else 'DISABLED (read-only)'}")
    print(f"  AES-256-GCM E2E     : {'ENABLED' if args.e2e_key else 'OFF'}")
    print("=" * 68)

    server = HTTPServer((args.host, args.port), QuotaBridgeHandler)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped KIWI Quota Bridge.")


if __name__ == "__main__":
    main()
