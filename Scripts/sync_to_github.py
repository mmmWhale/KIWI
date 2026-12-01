#!/usr/bin/env python3
"""
KIWI GitHub Atomic Sync Utility (VCS Manifest + .gitignore Enforced)
====================================================================
Pushes ONLY version-controlled KIWI files to https://github.com/mmmWhale/KIWI (main)
using GitHub's Git Data REST API (Blobs -> Tree -> Commit -> Ref).

File Selection Policy (Defense-in-Depth):
  1. Primary: Reads `git ls-files -z` when a `.git` repository and `git` CLI exist,
     ensuring untracked local files (`.env`, `secrets.plist`, etc.) are never included.
  2. Fallback: Uses the explicit `VERSIONED_MANIFEST` allowlist when running in a
     standalone archive without `.git` / `git` CLI (never blind `rglob("*")`).
  3. Filter: Evaluates `.gitignore` rules (including directory, glob, and `!` negation
     patterns) plus a hard secret-filename/token guard before uploading any blob.
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import fnmatch
import json
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

WORKSPACE = Path(__file__).resolve().parent.parent

# Explicit version-controlled repository manifest used when `.git` / `git ls-files` is unavailable.
VERSIONED_MANIFEST: tuple[str, ...] = (
    ".gitignore",
    "README.md",
    "project.yml",
    "Preview/index.html",
    "Scripts/cloudflare_worker_relay.js",
    "Scripts/kiwi_quota_bridge.py",
    "Scripts/sync_to_github.py",
    "KIWI.xcodeproj/project.pbxproj",
    "KIWI.xcodeproj/project.xcworkspace/contents.xcworkspacedata",
    "KIWI/Assets.xcassets/Contents.json",
    "KIWI/Assets.xcassets/AccentColor.colorset/Contents.json",
    "KIWI/Assets.xcassets/AppIcon.appiconset/Contents.json",
    "KIWI/Assets.xcassets/AppIcon.appiconset/AppIcon.png",
    "KIWI/Info.plist",
    "KIWI/KIWI.entitlements",
    "KIWI/KIWIApp.swift",
    "KIWI/Services/LocalAppDiscoveryService.swift",
    "KIWI/Views/CountdownAndToolsView.swift",
    "KIWI/Views/FolderBuilderView.swift",
    "KIWI/Views/MainTabView.swift",
    "KIWI/Views/QuotaConfigView.swift",
    "KIWI/Views/StyleStudioView.swift",
    "KIWI/Views/WidgetGalleryView.swift",
    "KIWIWidgets/Info.plist",
    "KIWIWidgets/KIWIWidgets.entitlements",
    "KIWIWidgets/KIWIWidgetBundle.swift",
    "KIWIWidgets/KIWIWidgetIntents.swift",
    "Shared/DesignSystem/DotMatrixRenderer.swift",
    "Shared/DesignSystem/ProgressAndRings.swift",
    "Shared/DesignSystem/StyleContainers.swift",
    "Shared/Models/KIWIModels.swift",
    "Shared/Models/KIWIStore.swift",
    "Shared/Models/KIWITheme.swift",
    "Shared/Services/CalendarService.swift",
    "Shared/Services/KeychainVault.swift",
    "Shared/Services/QuotaMonitorService.swift",
    "Shared/Services/RefreshIntent.swift",
    "Shared/Services/SystemTelemetryService.swift",
    "Shared/Services/WeatherService.swift",
    "Shared/WidgetViews/KIWIModuleViews.swift",
)

_PAT_PREFIX = "".join(["github", "_pat_"])
SECRET_TOKEN_REGEX = re.compile(rf"({_PAT_PREFIX}[A-Za-z0-9_]{{20,}}|ghp_[A-Za-z0-9]{{20,}}|sk-ant-[A-Za-z0-9_-]{{16,}})")


def load_gitignore_rules(workspace: Path) -> list[tuple[bool, bool, bool, str]]:
    """Returns list of (negated, dir_only, anchored, pattern) tuples parsed from .gitignore."""
    gi_path = workspace / ".gitignore"
    if not gi_path.exists():
        return []
    rules: list[tuple[bool, bool, bool, str]] = []
    for raw_line in gi_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        negated = line.startswith("!")
        if negated:
            line = line[1:].strip()
        dir_only = line.endswith("/")
        if dir_only:
            line = line.rstrip("/")
        anchored = "/" in line
        line = line.lstrip("/")
        if line:
            rules.append((negated, dir_only, anchored, line))
    return rules


def is_ignored_by_gitignore(rel_posix: str, rules: list[tuple[bool, bool, bool, str]]) -> bool:
    """Evaluates standard .gitignore rules against a relative POSIX file path."""
    parts = rel_posix.split("/")
    basename = parts[-1]
    if ".git" in parts or "__pycache__" in parts:
        return True

    ignored = False
    for negated, dir_only, anchored, pat in rules:
        matched = False
        if dir_only:
            if anchored:
                matched = any("/".join(parts[:i]) == pat for i in range(1, len(parts)))
            else:
                matched = any(fnmatch.fnmatchcase(seg, pat) for seg in parts[:-1])
        elif anchored:
            matched = fnmatch.fnmatchcase(rel_posix, pat)
        else:
            matched = fnmatch.fnmatchcase(basename, pat) or fnmatch.fnmatchcase(rel_posix, pat)

        if matched:
            ignored = not negated
    return ignored


def collect_publish_files(workspace: Path = WORKSPACE) -> list[Path]:
    """Selects publishable files strictly from Git index (or VERSIONED_MANIFEST) filtered by .gitignore."""
    rules = load_gitignore_rules(workspace)
    candidates: list[Path] = []

    git_bin = shutil.which("git")
    if (workspace / ".git").exists() and git_bin:
        proc = subprocess.run(
            [git_bin, "-C", str(workspace), "ls-files", "-z"],
            check=True,
            capture_output=True,
        )
        rel_entries = [e for e in proc.stdout.decode("utf-8").split("\0") if e]
        candidates = [workspace / rel for rel in sorted(set(rel_entries))]
    else:
        for rel in VERSIONED_MANIFEST:
            fp = workspace / rel
            if not fp.is_file():
                raise FileNotFoundError(f"Manifest file missing on disk: {rel}")
            candidates.append(fp)

    selected: list[Path] = []
    for fp in sorted(candidates, key=lambda p: p.relative_to(workspace).as_posix()):
        if not fp.is_file():
            continue
        rel = fp.relative_to(workspace).as_posix()
        if is_ignored_by_gitignore(rel, rules):
            continue
        raw_bytes = fp.read_bytes()
        text_preview = raw_bytes[:65536].decode("utf-8", errors="ignore")
        if SECRET_TOKEN_REGEX.search(text_preview):
            raise RuntimeError(f"Refusing to publish {rel}: detected hardcoded secret token pattern!")
        selected.append(fp)
    return selected


def gh_api(method: str, path: str, token: str, payload: dict | None = None) -> tuple[int, dict]:
    url = f"https://api.github.com{path}"
    body = json.dumps(payload).encode("utf-8") if payload is not None else None
    for attempt in range(4):
        req = urllib.request.Request(url, data=body, method=method)
        req.add_header("Accept", "application/vnd.github+json")
        req.add_header("Authorization", f"Bearer {token}")
        req.add_header("X-GitHub-Api-Version", "2022-11-28")
        req.add_header("User-Agent", "KIWI-GitHub-Sync")
        if body is not None:
            req.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                raw = resp.read().decode("utf-8")
                return resp.status, (json.loads(raw) if raw else {})
        except urllib.error.HTTPError as exc:
            err = exc.read().decode("utf-8", errors="ignore")
            try:
                return exc.code, json.loads(err)
            except Exception:
                return exc.code, {"message": err}
        except Exception:
            if attempt == 3:
                raise
            time.sleep(0.5 * (attempt + 1))
    return 500, {}


def main() -> None:
    parser = argparse.ArgumentParser(description="Push KIWI workspace to GitHub via REST API")
    parser.add_argument("--owner", default="mmmWhale", help="GitHub owner (default: mmmWhale)")
    parser.add_argument("--repo", default="KIWI", help="GitHub repo (default: KIWI)")
    parser.add_argument("--branch", default="main", help="Branch name (default: main)")
    parser.add_argument("--token", required=True, help="GitHub PAT with Contents: Read and write")
    parser.add_argument(
        "--message",
        default="fix: keychain dictionary syntax & shared keychain migration, strict connectionMode dispatch, 0% weekly usage bug, LAN bridge default bind, and VCS manifest gitignore sync",
        help="Git commit message",
    )
    args = parser.parse_args()

    files = collect_publish_files(WORKSPACE)

    st, ref = gh_api("GET", f"/repos/{args.owner}/{args.repo}/git/ref/heads/{args.branch}", args.token)
    if st != 200:
        print(f"ERROR reading branch {args.branch} ({st}): {ref}", file=sys.stderr)
        sys.exit(1)
    parent_sha = ref["object"]["sha"]

    print(f"Uploading {len(files)} version-controlled files to {args.owner}/{args.repo}@{args.branch}...")

    def upload_blob(fp: Path) -> dict:
        rel = fp.relative_to(WORKSPACE).as_posix()
        b64 = base64.b64encode(fp.read_bytes()).decode("ascii")
        code, resp = gh_api("POST", f"/repos/{args.owner}/{args.repo}/git/blobs", args.token, {"content": b64, "encoding": "base64"})
        if code != 201:
            raise RuntimeError(f"403/Error uploading {rel} ({code}): {resp.get('message', resp)} (Check PAT 'Contents: Read and write' permission)")
        return {
            "path": rel,
            "mode": "100755" if rel.endswith(".py") else "100644",
            "type": "blob",
            "sha": resp["sha"],
        }

    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        tree_entries = sorted(pool.map(upload_blob, files), key=lambda x: x["path"])

    t_code, t_resp = gh_api("POST", f"/repos/{args.owner}/{args.repo}/git/trees", args.token, {"tree": tree_entries})
    if t_code != 201:
        raise RuntimeError(f"Tree creation failed ({t_code}): {t_resp}")

    c_code, c_resp = gh_api(
        "POST",
        f"/repos/{args.owner}/{args.repo}/git/commits",
        args.token,
        {
            "message": args.message,
            "tree": t_resp["sha"],
            "parents": [parent_sha],
        },
    )
    if c_code != 201:
        raise RuntimeError(f"Commit creation failed ({c_code}): {c_resp}")

    u_code, u_resp = gh_api(
        "PATCH",
        f"/repos/{args.owner}/{args.repo}/git/refs/heads/{args.branch}",
        args.token,
        {"sha": c_resp["sha"], "force": False},
    )
    if u_code != 200:
        raise RuntimeError(f"Branch ref update failed ({u_code}): {u_resp}")

    print(f"Done! Pushed {len(tree_entries)} files -> https://github.com/{args.owner}/{args.repo}/commit/{c_resp['sha']}")


if __name__ == "__main__":
    main()
