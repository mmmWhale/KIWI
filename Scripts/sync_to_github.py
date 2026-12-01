#!/usr/bin/env python3
"""
KIWI GitHub Atomic Sync Utility (VCS Manifest + .gitignore + Safe `base_tree` Drift Guard)
==========================================================================================
Pushes ONLY changed/added version-controlled KIWI files to https://github.com/mmmWhale/KIWI (main)
using GitHub's Git Data REST API with `base_tree` incremental updates so an outdated local copy
CANNOT accidentally delete files added on the remote branch.

Safety Guarantees:
  1. File Selection: Uses `git ls-files -z` when `.git` + `git` CLI exist; otherwise uses the
     explicit `VERSIONED_MANIFEST` allowlist (never blind `rglob("*")`).
  2. Ignore & Secret Guard: Enforces `.gitignore` rules + hardcoded token regex rejection.
  3. Safe `base_tree` & Drift Guard: Fetches the remote parent commit's tree, computes exact
     Git blob SHA-1 locally, uploads ONLY modified/added files via `base_tree`, and REFUSES
     to delete any remote-only file unless explicitly confirmed via `--allow-delete <path>`.
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import fnmatch
import hashlib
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


def git_blob_sha1(data: bytes) -> str:
    header = f"blob {len(data)}\0".encode("ascii")
    return hashlib.sha1(header + data).hexdigest()


def load_gitignore_rules(workspace: Path) -> list[tuple[bool, bool, bool, str]]:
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


def plan_incremental_tree_changes(
    workspace: Path,
    local_files: list[Path],
    remote_blobs: dict[str, str],
    allowed_deletes: set[str] | None = None,
) -> tuple[list[Path], list[str], list[str]]:
    """
    Computes incremental diff against remote tree:
      - to_upload: local files whose Git blob SHA-1 differs from remote (or are new)
      - confirmed_deletes: remote-only paths explicitly allowed in `allowed_deletes`
      - unexpected_remote_only: remote-only paths NOT allowed to be deleted (drift guard!)
    """
    allowed = allowed_deletes or set()
    local_rel_set: set[str] = set()
    to_upload: list[Path] = []

    for fp in local_files:
        rel = fp.relative_to(workspace).as_posix()
        local_rel_set.add(rel)
        local_sha = git_blob_sha1(fp.read_bytes())
        if remote_blobs.get(rel) != local_sha:
            to_upload.append(fp)

    remote_only = sorted(p for p in remote_blobs if p not in local_rel_set)
    confirmed_deletes = [p for p in remote_only if p in allowed]
    unexpected_remote_only = [p for p in remote_only if p not in allowed]
    return to_upload, confirmed_deletes, unexpected_remote_only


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
    parser = argparse.ArgumentParser(description="Push KIWI workspace incrementally to GitHub via REST API (`base_tree`)")
    parser.add_argument("--owner", default="mmmWhale", help="GitHub owner (default: mmmWhale)")
    parser.add_argument("--repo", default="KIWI", help="GitHub repo (default: KIWI)")
    parser.add_argument("--branch", default="main", help="Branch name (default: main)")
    parser.add_argument("--token", required=True, help="GitHub PAT with Contents: Read and write")
    parser.add_argument("--expected-parent", default="", help="Optional expected remote HEAD commit SHA to guard against concurrent remote updates")
    parser.add_argument("--allow-delete", action="append", default=[], help="Explicitly confirm deletion of a remote-only file path (repeatable)")
    parser.add_argument(
        "--message",
        default="fix: complete P1/P2 audit sweep (explicit shared Keychain migration, isolated tokens, atomic runtime merge, Swift 6 isolation, quota/calendar/weather accuracy, LAN auth, Worker hardening, base_tree sync)",
        help="Git commit message",
    )
    args = parser.parse_args()

    files = collect_publish_files(WORKSPACE)

    st, ref = gh_api("GET", f"/repos/{args.owner}/{args.repo}/git/ref/heads/{args.branch}", args.token)
    if st != 200:
        print(f"ERROR reading branch {args.branch} ({st}): {ref}", file=sys.stderr)
        sys.exit(1)
    parent_sha = ref["object"]["sha"]
    if args.expected_parent and not parent_sha.startswith(args.expected_parent):
        print(f"ABORT: remote HEAD is {parent_sha}, expected {args.expected_parent}. Pull/reconcile first.", file=sys.stderr)
        sys.exit(1)

    cm_code, cm_resp = gh_api("GET", f"/repos/{args.owner}/{args.repo}/git/commits/{parent_sha}", args.token)
    if cm_code != 200:
        print(f"ERROR reading parent commit {parent_sha} ({cm_code}): {cm_resp}", file=sys.stderr)
        sys.exit(1)
    parent_tree_sha = cm_resp["tree"]["sha"]

    tr_code, tr_resp = gh_api("GET", f"/repos/{args.owner}/{args.repo}/git/trees/{parent_tree_sha}?recursive=1", args.token)
    if tr_code != 200:
        print(f"ERROR reading parent tree {parent_tree_sha} ({tr_code}): {tr_resp}", file=sys.stderr)
        sys.exit(1)
    if tr_resp.get("truncated"):
        print("ABORT: remote tree listing was truncated; refusing to construct incremental diff safely.", file=sys.stderr)
        sys.exit(1)

    remote_blobs = {
        entry["path"]: entry["sha"]
        for entry in tr_resp.get("tree", [])
        if entry.get("type") == "blob"
    }

    to_upload, confirmed_deletes, unexpected_remote_only = plan_incremental_tree_changes(
        WORKSPACE,
        files,
        remote_blobs,
        allowed_deletes=set(args.allow_delete),
    )

    if unexpected_remote_only:
        print("ABORT: Remote branch contains files absent from local publish set (would be deleted):", file=sys.stderr)
        for p in unexpected_remote_only:
            print(f"  - {p}", file=sys.stderr)
        print("Pull/sync remote changes first, or pass --allow-delete <path> for intentional deletions.", file=sys.stderr)
        sys.exit(1)

    if not to_upload and not confirmed_deletes:
        print(f"Up-to-date! No file changes relative to {args.owner}/{args.repo}@{args.branch} ({parent_sha[:7]}).")
        return

    print(
        f"Syncing {len(to_upload)} changed/new file(s) and {len(confirmed_deletes)} explicit deletion(s) "
        f"on top of base_tree {parent_tree_sha[:7]} ({args.owner}/{args.repo}@{args.branch})..."
    )

    def upload_blob(fp: Path) -> dict:
        rel = fp.relative_to(WORKSPACE).as_posix()
        b64 = base64.b64encode(fp.read_bytes()).decode("ascii")
        code, resp = gh_api("POST", f"/repos/{args.owner}/{args.repo}/git/blobs", args.token, {"content": b64, "encoding": "base64"})
        if code != 201:
            raise RuntimeError(f"Error uploading {rel} ({code}): {resp.get('message', resp)}")
        return {
            "path": rel,
            "mode": "100755" if rel.endswith(".py") else "100644",
            "type": "blob",
            "sha": resp["sha"],
        }

    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        delta_entries = sorted(pool.map(upload_blob, to_upload), key=lambda x: x["path"])

    for del_path in confirmed_deletes:
        delta_entries.append({
            "path": del_path,
            "mode": "100644",
            "type": "blob",
            "sha": None,
        })

    t_code, t_resp = gh_api(
        "POST",
        f"/repos/{args.owner}/{args.repo}/git/trees",
        args.token,
        {"base_tree": parent_tree_sha, "tree": delta_entries},
    )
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

    print(f"Done! Committed {len(delta_entries)} delta entry(s) -> https://github.com/{args.owner}/{args.repo}/commit/{c_resp['sha']}")


if __name__ == "__main__":
    main()
