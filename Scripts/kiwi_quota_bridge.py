#!/usr/bin/env python3
"""
KIWI Real AI Quota Bridge & Secure Non-LAN Cloud Relay (macOS / Windows / Linux)
================================================================================
Reads REAL local AI CLI credentials & live quota endpoints on your computer:
  1. Claude Code (`~/.claude/.credentials.json` -> api.anthropic.com/api/oauth/usage)
  2. OpenAI Codex (`~/.codex/auth.json` -> chatgpt.com/backend-api/wham/usage,
     mapped strictly by each window's `limit_window_seconds` + `reset_after_seconds`,
     preserving non-standard windows in `quotaWindows`)
  3. Google Antigravity (auto-detects Windows / macOS / Linux):
       - Priority 1: Antigravity CLI (`agy -p /usage --output-format json`)
         Pass `--auto-install-agy` to auto-install `agy` via the official installer
         (first-time setup still requires running `agy` once for Google OAuth login).
       - Priority 2: Running Antigravity Desktop App local Language Server
         (`RetrieveUserQuotaSummary` / `GetUserStatus` with single-model-group selection
         and disabled-bucket filtering).
       - Priority 3: Upstream unavailable -> reports `quotaStatus: "unknown"` with
         event-timestamp-filtered local activity counts (never fabricates quota %).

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

Secure Non-LAN (5G / Remote) Modes:
  A) Zero-Port Private GitHub Gist Sync (Recommended — Zero Open Ports!):
       python Scripts/kiwi_quota_bridge.py \
         --gist-id <YOUR_PRIVATE_GIST_ID> \
         --gist-token <GIST_ONLY_PAT> \
         --e2e-key <YOUR_PASSPHRASE> \
         --auto-install-agy \
         --interval 180
     Add `--serve-http` if you also want the local LAN HTTP server enabled.
     Then in KIWI on iPhone -> Remote URL: gist://<YOUR_PRIVATE_GIST_ID>

  B) Authenticated HTTPS Tunnel (Cloudflare Tunnel / Tailscale):
       python Scripts/kiwi_quota_bridge.py \
         --host 127.0.0.1 \
         --port 8765 \
         --auth-token <RANDOM_BEARER_SECRET> \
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
import platform
import re
import secrets
import shutil
import socket
import ssl
import subprocess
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
    # Also check nested payload/meta dicts if present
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
            # Skip files untouched for > 7 days as an optimization, but ALWAYS filter lines by event timestamp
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


def _parse_codex_rate_limit(data: dict[str, Any], now: int) -> dict[str, Any] | None:
    rl = data.get("rate_limit")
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

    return {
        "platform": "codex",
        "planLabel": data.get("plan_type", "Codex Live"),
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
                "User-Agent": "KIWI-Quota-Bridge/2.2",
            },
        )
        if 200 <= code < 300 and isinstance(data, dict):
            parsed = _parse_codex_rate_limit(data, int(time.time()))
            if parsed is not None:
                return parsed

    # Upstream unavailable: NEVER fabricate quota percentages from historical log line counts.
    # Report quota as unknown and (if local sessions exist) attach event-timestamp-filtered activity counts.
    codex_sessions = Path.home() / ".codex" / "sessions"
    if not codex_sessions.exists():
        return None

    now = time.time()
    session_files = glob.glob(str(codex_sessions / "**" / "*.jsonl"), recursive=True)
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
        tier_name = plan_info.get("planName") or plan_info.get("teamsTier") or user_status.get("planName")
        if isinstance(tier_name, str) and tier_name.strip():
            plan = tier_name.strip()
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


def _find_agy_cli() -> str | None:
    is_win = platform.system() == "Windows"
    candidates = ["agy.cmd", "agy.exe", "agy"] if is_win else ["agy"]
    for name in candidates:
        found = shutil.which(name)
        if found:
            return found
    # Also check official default install locations when PATH hasn't been reloaded yet
    default_paths = (
        [
            Path(os.environ.get("LOCALAPPDATA", "")) / "agy" / "bin" / "agy.exe",
            Path.home() / "AppData" / "Local" / "agy" / "bin" / "agy.exe",
        ]
        if is_win
        else [
            Path.home() / ".local" / "bin" / "agy",
            Path("/opt/homebrew/bin/agy"),
            Path("/usr/local/bin/agy"),
        ]
    )
    for fp in default_paths:
        if fp.is_file():
            return str(fp)
    return None


def ensure_agy_cli_installed() -> bool:
    """Installs Google Antigravity CLI (`agy`) using the official OS-specific installer."""
    if _find_agy_cli():
        print("[KIWI Setup] Antigravity CLI (agy) is already installed.")
        return True

    os_name = platform.system()
    print(f"[KIWI Setup] Antigravity CLI (agy) not found on {os_name}. Running official installer...")
    if os_name == "Windows":
        cmd = [
            "powershell",
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-Command",
            "irm https://antigravity.google/cli/install.ps1 | iex",
        ]
    else:
        cmd = ["bash", "-c", "curl -fsSL https://antigravity.google/cli/install.sh | bash"]

    try:
        proc = subprocess.run(cmd, timeout=180)
        if proc.returncode == 0 and _find_agy_cli():
            print("[KIWI Setup] Antigravity CLI (agy) installed successfully!")
            print("[KIWI Setup] First-time setup: run `agy` once in your terminal to complete Google OAuth sign-in.")
            return True
        print(f"[KIWI Setup] Installer exited with code {proc.returncode}.", file=sys.stderr)
        return False
    except Exception as exc:
        print(f"[KIWI Setup] Auto-install failed: {exc}", file=sys.stderr)
        return False


_AGY_CLI_AUTH_COOLDOWN_UNTIL = 0.0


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
    global _AGY_CLI_AUTH_COOLDOWN_UNTIL
    agy_bin = _find_agy_cli()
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

    # Keep local OS keyring access intact (do not fake SSH_CONNECTION on Windows/macOS),
    # while still suppressing browser auto-launch if a token expires.
    headless_env = dict(os.environ)
    headless_env["NO_BROWSER"] = "1"
    headless_env["BROWSER"] = "false"

    # 1) Try JSON output first (agy 1.2.2+)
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
            # Timeout commonly means agy is waiting on interactive auth; cool down for 10 min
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


def fetch_real_antigravity_quota(cap_5h: int = 1200, cap_7d: int = 6000) -> dict[str, Any] | None:
    # Priority 1: Antigravity CLI (`agy -p /usage`) if installed
    cli_result = _fetch_antigravity_via_cli()
    if cli_result is not None:
        return cli_result

    # Priority 2: Running Antigravity Desktop App local Language Server (Windows / macOS / Linux)
    ls_result = _fetch_antigravity_via_desktop_ls()
    if ls_result is not None:
        return ls_result

    # Priority 3: Upstream unavailable -> NEVER fabricate quota percentages from historical logs.
    # Count recent events by each line's own timestamp and report quotaStatus="unknown".
    brain_dir = Path.home() / ".gemini" / "antigravity" / "brain"
    if not brain_dir.exists():
        return None

    transcript_files: list[str | Path] = []
    for conv_dir in brain_dir.iterdir():
        if not conv_dir.is_dir():
            continue
        transcript = conv_dir / ".system_generated" / "logs" / "transcript.jsonl"
        if transcript.exists():
            transcript_files.append(transcript)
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


_LAST_VALID_LOCK = threading.Lock()
_LAST_VALID_RAW_SNAPSHOT: dict[str, Any] | None = None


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
    valid_accounts = [acct for acct in account_list if _is_valid_quota_account(acct)]
    if not valid_accounts:
        return None

    item_epochs = [
        ts for item in valid_accounts
        if (ts := _positive_epoch(item.get("sampledAt"))) is not None
    ]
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
    code, _ = _http_json(
        "PATCH",
        f"https://api.github.com/gists/{gist_id}",
        {
            "Authorization": f"Bearer {gist_token}",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "KIWI-Quota-Bridge/2.2",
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
            payload_obj = build_quota_payload(
                self.agy_5h_cap,
                self.agy_7d_cap,
                self.e2e_key,
                allow_cached=True,
            )
            if payload_obj is None:
                body = b'{"error":"No valid quota samples available"}'
                self.send_response(503)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Cache-Control", "no-store")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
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
    if gist_id and gist_token:
        ok = push_to_private_gist(gist_id, gist_token, payload)
        print(f"[KIWI Gist Relay] {'OK' if ok else 'FAILED'} -> gist://{gist_id} (E2E={'ON' if e2e_key else 'OFF'})")
        any_ok = any_ok or ok
    if push_url:
        ok = push_to_remote_worker(push_url, auth_token, payload)
        print(f"[KIWI Worker Relay] {'OK' if ok else 'FAILED'} -> {push_url}")
        any_ok = any_ok or ok
    return any_ok


def main() -> None:
    parser = argparse.ArgumentParser(description="KIWI Real AI Quota Bridge & Secure Remote Relay")
    parser.add_argument("--host", default=None, help="Bind host for local HTTP server (default: 0.0.0.0 when HTTP server is enabled)")
    parser.add_argument("--port", type=int, default=None, help="Port for local HTTP server (default: 8765 when HTTP server is enabled)")
    parser.add_argument("--serve-http", action="store_true", help="Explicitly enable local HTTP server alongside Gist/Worker cloud push")
    parser.add_argument("--auth-token", default="", help="Bearer token (auto-generated automatically when binding to non-loopback hosts if omitted)")
    parser.add_argument("--enable-write", action="store_true", help="Explicitly enable authenticated POST /api/v1/quota local override writes (disabled by default)")
    parser.add_argument("--e2e-key", default="", help="Optional AES-256-GCM E2E passphrase (matches KIWI iOS CryptoKit)")
    parser.add_argument("--gist-id", default="", help="Private GitHub Gist ID for zero-port non-LAN 5G sync")
    parser.add_argument("--gist-token", default="", help="GitHub PAT with gist scope only")
    parser.add_argument("--push-url", default="", help="Optional Cloudflare Worker HTTPS URL to push updates to")
    parser.add_argument("--interval", type=int, default=180, help="Cloud push interval in seconds (default: 180)")
    parser.add_argument("--agy-5h-cap", type=int, default=1200)
    parser.add_argument("--agy-7d-cap", type=int, default=6000)
    parser.add_argument("--auto-install-agy", action="store_true", help="Automatically install Antigravity CLI (agy) if missing (Windows/macOS/Linux)")
    args = parser.parse_args()

    if args.auto_install_agy:
        ensure_agy_cli_installed()

    has_cloud_relay = bool((args.gist_id and args.gist_token) or args.push_url)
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
                    args.e2e_key,
                    args.gist_id,
                    args.gist_token,
                    args.push_url,
                    args.auth_token,
                )
            except Exception as exc:
                print(f"[KIWI Relay Error] {exc}", file=sys.stderr)
            time.sleep(max(30, args.interval))

    print("=" * 68)
    print("  KIWI Real AI Quota Bridge & Secure Remote Relay Running!")
    if args.gist_id:
        print(f"  Non-LAN 5G Gist URL : gist://{args.gist_id}")
    if args.push_url:
        print(f"  Non-LAN Worker URL  : {args.push_url}")

    if not run_http:
        print("  Local HTTP Server   : DISABLED (zero-port push-only mode; pass --serve-http to enable)")
        print(f"  AES-256-GCM E2E     : {'ENABLED' if args.e2e_key else 'OFF'}")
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
    QuotaBridgeHandler.e2e_key = args.e2e_key
    QuotaBridgeHandler.enable_write = allow_write

    if has_cloud_relay:
        threading.Thread(target=relay_loop, daemon=True).start()

    is_loopback_only = bind_host in LOOPBACK_HOSTS
    display_host = bind_host if is_loopback_only else (detect_lan_ip() if bind_host in ("0.0.0.0", "::", "") else bind_host)
    if is_loopback_only:
        print(f"  Local Loopback URL  : http://{display_host}:{bind_port}/api/v1/quota (127.0.0.1 only)")
    else:
        print(f"  Local LAN Bridge URL: http://{display_host}:{bind_port}/api/v1/quota (listening on {bind_host}:{bind_port})")
    if auto_generated:
        print(f"  Pairing Bearer Token: {effective_token}  (auto-generated; paste into KIWI)")
    else:
        print(f"  Bearer Auth         : {'ENABLED' if effective_token else 'OFF (loopback only)'}")
    print(f"  POST Write Override : {'ENABLED' if allow_write else 'DISABLED (read-only)'}")
    print(f"  AES-256-GCM E2E     : {'ENABLED' if args.e2e_key else 'OFF'}")
    print("=" * 68)

    server = HTTPServer((bind_host, bind_port), QuotaBridgeHandler)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped KIWI Quota Bridge.")


if __name__ == "__main__":
    main()
