#!/usr/bin/env python3
"""
KIWI GitHub Atomic Sync Utility (VCS Manifest + .gitignore + 3-Way Conflict & LF Guard)
========================================================================================
Pushes ONLY changed/added version-controlled KIWI files to https://github.com/mmmWhale/KIWI (main)
using GitHub's Git Data REST API with `base_tree` incremental updates.

Safety Guarantees:
  1. File Selection: Uses `git ls-files -z` when `.git` + `git` CLI exist; otherwise uses the
     explicit `VERSIONED_MANIFEST` allowlist (never blind `rglob("*")`).
  2. Ignore & Secret Guard: Enforces `.gitignore` rules + hardcoded token regex rejection.
  3. Canonical LF Normalization: Normalizes CRLF -> LF on text files (leaving binaries byte-exact)
     for BOTH Git blob SHA-1 comparison and upload, so clean Windows checkouts produce 0 diffs.
  4. 3-Way Remote Conflict & Drift Guard: Compares local blobs against BOTH remote blobs and the
     local baseline (`git ls-tree -r HEAD`, `--base-commit`, or `.kiwi_sync_state.json`). Refuses
     to upload any file whose remote blob diverged from the baseline (preventing stale overwrites
     and 3-way conflicts) and refuses to delete remote-only files unless explicitly confirmed via
     `--allow-delete <path>`.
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
SYNC_STATE_FILENAME = ".kiwi_sync_state.json"

BINARY_EXTENSIONS: frozenset[str] = frozenset({
    ".png", ".jpg", ".jpeg", ".gif", ".webp", ".icns", ".ico",
    ".pdf", ".zip", ".car", ".ttf", ".otf", ".woff", ".woff2",
})

VERSIONED_MANIFEST: tuple[str, ...] = (
    ".gitattributes",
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
    "KIWI/Assets.xcassets/LaunchBackground.colorset/Contents.json",
    "KIWI/Assets.xcassets/DuoTabIcon.imageset/Contents.json",
    "KIWI/Assets.xcassets/DuoTabIcon.imageset/DuoTabIcon@2x.png",
    "KIWI/Assets.xcassets/DuoTabIcon.imageset/DuoTabIcon@3x.png",
    "KIWI/Assets.xcassets/AppIcon.appiconset/Contents.json",
    "KIWI/Assets.xcassets/AppIcon.appiconset/AppIcon.png",
    "KIWI/Info.plist",
    "KIWI/KIWI.entitlements",
    "KIWI/KIWIDebug.entitlements",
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
    "KIWIWidgets/KIWIWidgetsDebug.entitlements",
    "KIWIWidgets/KIWIWidgetBundle.swift",
    "KIWIWidgets/KIWIWidgetIntents.swift",
    "Shared/DesignSystem/DotMatrixRenderer.swift",
    "Shared/Resources/KIWIDotMatrix.ttf",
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


def is_binary_content(fp: Path, raw: bytes) -> bool:
    if fp.suffix.lower() in BINARY_EXTENSIONS:
        return True
    return b"\x00" in raw[:8192]


def canonicalize_blob_bytes(fp: Path, raw: bytes) -> bytes:
    """Normalizes text CRLF -> LF to match canonical Git blob storage across Windows/macOS/Linux."""
    if is_binary_content(fp, raw):
        return raw
    return raw.replace(b"\r\n", b"\n")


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
    if ".git" in parts or "__pycache__" in parts or basename == SYNC_STATE_FILENAME:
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


def load_local_base_state(workspace: Path) -> tuple[str | None, dict[str, str] | None]:
    """
    Loads the local baseline commit SHA and `{rel_path: blob_sha}` mapping from:
      1. Local Git repository HEAD (`git rev-parse HEAD` + `git ls-tree -r -z HEAD`), or
      2. Ignored local sync state file (`.kiwi_sync_state.json`) written on previous syncs.
    Returns `(None, None)` if no baseline exists.
    """
    git_bin = shutil.which("git")
    if (workspace / ".git").exists() and git_bin:
        head_proc = subprocess.run(
            [git_bin, "-C", str(workspace), "rev-parse", "HEAD"],
            capture_output=True,
            text=True,
        )
        if head_proc.returncode == 0:
            head_sha = head_proc.stdout.strip()
            tree_proc = subprocess.run(
                [git_bin, "-C", str(workspace), "ls-tree", "-r", "-z", "HEAD"],
                capture_output=True,
            )
            if tree_proc.returncode == 0:
                blobs: dict[str, str] = {}
                for entry in tree_proc.stdout.decode("utf-8", errors="surrogateescape").split("\0"):
                    if not entry or "\t" not in entry:
                        continue
                    meta, path = entry.split("\t", 1)
                    parts = meta.split()
                    if len(parts) >= 3 and parts[1] == "blob":
                        blobs[path] = parts[2]
                return head_sha, blobs

    state_path = workspace / SYNC_STATE_FILENAME
    if state_path.is_file():
        try:
            saved = json.loads(state_path.read_text(encoding="utf-8"))
            commit_sha = saved.get("commit_sha")
            blobs = saved.get("blobs")
            if isinstance(commit_sha, str) and isinstance(blobs, dict):
                clean_blobs = {str(k): str(v) for k, v in blobs.items()}
                return commit_sha, clean_blobs
        except Exception:
            pass

    return None, None


def save_local_base_state(workspace: Path, commit_sha: str, blobs: dict[str, str]) -> None:
    """Persists last-synced commit SHA and blob SHAs for non-Git workspaces (ignored by .gitignore)."""
    if (workspace / ".git").exists():
        return
    state_path = workspace / SYNC_STATE_FILENAME
    payload = {
        "commit_sha": commit_sha,
        "blobs": dict(sorted(blobs.items())),
    }
    state_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8", newline="\n")


def plan_incremental_tree_changes(
    workspace: Path,
    local_files: list[Path],
    remote_blobs: dict[str, str],
    allowed_deletes: set[str] | None = None,
    base_blobs: dict[str, str] | None = None,
) -> tuple[list[Path], list[str], list[str], list[str]]:
    """
    Computes safe 3-way incremental diff against the remote tree:
      - to_upload: local files that changed cleanly relative to BOTH base and remote (`remote_sha == base_sha`)
      - confirmed_deletes: remote-only paths explicitly allowed in `allowed_deletes`
      - unexpected_remote_only: remote-only paths NOT allowed to be deleted (drift guard!)
      - conflicts: files whose remote blob diverged from local baseline (stale local overwrite,
        3-way conflict, remote-deleted file, or existing remote file with no known baseline!)
    """
    allowed = allowed_deletes or set()
    effective_base = base_blobs
    if effective_base is None:
        _, effective_base = load_local_base_state(workspace)

    local_rel_set: set[str] = set()
    to_upload: list[Path] = []
    conflicts: list[str] = []

    for fp in local_files:
        rel = fp.relative_to(workspace).as_posix()
        local_rel_set.add(rel)
        canonical = canonicalize_blob_bytes(fp, fp.read_bytes())
        local_sha = git_blob_sha1(canonical)
        remote_sha = remote_blobs.get(rel)

        if remote_sha == local_sha:
            continue

        if effective_base is None:
            if remote_sha is None:
                # Brand-new file absent on remote is safe to create.
                to_upload.append(fp)
            else:
                # Existing remote file differs and we have NO baseline to prove remote wasn't edited!
                conflicts.append(rel)
            continue

        base_sha = effective_base.get(rel)
        if remote_sha == base_sha:
            # Remote has not diverged from our baseline (or both are None for a brand-new file).
            to_upload.append(fp)
        else:
            # Remote modified, added, or deleted this path since our baseline — NEVER silently overwrite!
            conflicts.append(rel)

    remote_only = sorted(p for p in remote_blobs if p not in local_rel_set)
    confirmed_deletes = [p for p in remote_only if p in allowed]
    unexpected_remote_only = [p for p in remote_only if p not in allowed]
    return to_upload, confirmed_deletes, unexpected_remote_only, sorted(conflicts)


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


def fetch_commit_blobs(owner: str, repo: str, commit_sha: str, token: str) -> tuple[str, dict[str, str]]:
    cm_code, cm_resp = gh_api("GET", f"/repos/{owner}/{repo}/git/commits/{commit_sha}", token)
    if cm_code != 200:
        raise RuntimeError(f"Error reading commit {commit_sha} ({cm_code}): {cm_resp}")
    tree_sha = cm_resp["tree"]["sha"]
    tr_code, tr_resp = gh_api("GET", f"/repos/{owner}/{repo}/git/trees/{tree_sha}?recursive=1", token)
    if tr_code != 200:
        raise RuntimeError(f"Error reading tree {tree_sha} ({tr_code}): {tr_resp}")
    if tr_resp.get("truncated"):
        raise RuntimeError("Remote tree listing was truncated; refusing to construct incremental diff safely.")
    blobs = {
        entry["path"]: entry["sha"]
        for entry in tr_resp.get("tree", [])
        if entry.get("type") == "blob"
    }
    return tree_sha, blobs


def main() -> None:
    parser = argparse.ArgumentParser(description="Push KIWI workspace incrementally to GitHub via REST API (`base_tree` + 3-way conflict guard)")
    parser.add_argument("--owner", default="mmmWhale", help="GitHub owner (default: mmmWhale)")
    parser.add_argument("--repo", default="KIWI", help="GitHub repo (default: KIWI)")
    parser.add_argument("--branch", default="main", help="Branch name (default: main)")
    parser.add_argument("--token", required=True, help="GitHub PAT with Contents: Read and write")
    parser.add_argument("--expected-parent", default="", help="Expected remote HEAD commit SHA to guard against concurrent remote updates")
    parser.add_argument("--base-commit", default="", help="Optional baseline commit SHA for 3-way conflict checking in non-Git workspaces")
    parser.add_argument("--allow-delete", action="append", default=[], help="Explicitly confirm deletion of a remote-only file path (repeatable)")
    parser.add_argument("--force-overwrite-conflicts", action="store_true", help="Explicitly override 3-way remote file conflicts (unsafe; disabled by default)")
    parser.add_argument(
        "--message",
        default="fix: resolve 4 edge cases (sync 3-way conflict & LF guard, Keychain scoped delete, cross-process atomic snapshot merge, stale bridge override timestamps)",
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

    try:
        parent_tree_sha, remote_blobs = fetch_commit_blobs(args.owner, args.repo, parent_sha, args.token)
    except RuntimeError as exc:
        print(f"ABORT: {exc}", file=sys.stderr)
        sys.exit(1)

    base_blobs: dict[str, str] | None = None
    if args.base_commit:
        try:
            _, base_blobs = fetch_commit_blobs(args.owner, args.repo, args.base_commit, args.token)
        except RuntimeError as exc:
            print(f"ABORT reading --base-commit: {exc}", file=sys.stderr)
            sys.exit(1)
    else:
        local_base_sha, local_base_blobs = load_local_base_state(WORKSPACE)
        if local_base_blobs is not None:
            base_blobs = local_base_blobs
            if local_base_sha and not parent_sha.startswith(local_base_sha) and not local_base_sha.startswith(parent_sha):
                print(
                    f"NOTE: Local baseline ({local_base_sha[:7]}) differs from remote HEAD ({parent_sha[:7]}); "
                    "running strict 3-way conflict detection.",
                    file=sys.stderr,
                )
        elif args.expected_parent:
            # Caller explicitly verified remote HEAD == expected_parent in a fresh non-Git workspace.
            base_blobs = remote_blobs

    to_upload, confirmed_deletes, unexpected_remote_only, conflicts = plan_incremental_tree_changes(
        WORKSPACE,
        files,
        remote_blobs,
        allowed_deletes=set(args.allow_delete),
        base_blobs=base_blobs,
    )

    if conflicts and not args.force_overwrite_conflicts:
        print("ABORT: Detected remote file conflict(s) or missing local baseline (refusing to overwrite remote edits):", file=sys.stderr)
        for p in conflicts:
            print(f"  - {p}", file=sys.stderr)
        print("Pull/reconcile remote changes first, specify --base-commit / --expected-parent, or pass --force-overwrite-conflicts.", file=sys.stderr)
        sys.exit(1)

    if conflicts and args.force_overwrite_conflicts:
        conflict_set = set(conflicts)
        to_upload = sorted(
            set(to_upload) | {fp for fp in files if fp.relative_to(WORKSPACE).as_posix() in conflict_set},
            key=lambda p: p.relative_to(WORKSPACE).as_posix(),
        )

    if unexpected_remote_only:
        print("ABORT: Remote branch contains files absent from local publish set (would be deleted):", file=sys.stderr)
        for p in unexpected_remote_only:
            print(f"  - {p}", file=sys.stderr)
        print("Pull/sync remote changes first, or pass --allow-delete <path> for intentional deletions.", file=sys.stderr)
        sys.exit(1)

    if not to_upload and not confirmed_deletes:
        save_local_base_state(WORKSPACE, parent_sha, remote_blobs)
        print(f"Up-to-date! No file changes relative to {args.owner}/{args.repo}@{args.branch} ({parent_sha[:7]}).")
        return

    print(
        f"Syncing {len(to_upload)} changed/new file(s) and {len(confirmed_deletes)} explicit deletion(s) "
        f"on top of base_tree {parent_tree_sha[:7]} ({args.owner}/{args.repo}@{args.branch})..."
    )

    def upload_blob(fp: Path) -> dict:
        rel = fp.relative_to(WORKSPACE).as_posix()
        canonical_bytes = canonicalize_blob_bytes(fp, fp.read_bytes())
        b64 = base64.b64encode(canonical_bytes).decode("ascii")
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

    u_code, u_resp = 0, {}
    for ref_attempt in range(4):
        u_code, u_resp = gh_api(
            "PATCH",
            f"/repos/{args.owner}/{args.repo}/git/refs/heads/{args.branch}",
            args.token,
            {"sha": c_resp["sha"], "force": False},
        )
        if u_code == 200:
            break
        if u_code == 422 and "Object does not exist" in str(u_resp.get("message", "")) and ref_attempt < 3:
            time.sleep(1.0 * (ref_attempt + 1))
            continue
        break
    if u_code != 200:
        raise RuntimeError(f"Branch ref update failed ({u_code}): {u_resp}")

    new_blobs = dict(remote_blobs)
    for entry in delta_entries:
        if entry["sha"] is None:
            new_blobs.pop(entry["path"], None)
        else:
            new_blobs[entry["path"]] = entry["sha"]
    save_local_base_state(WORKSPACE, c_resp["sha"], new_blobs)

    print(f"Done! Committed {len(delta_entries)} delta entry(s) -> https://github.com/{args.owner}/{args.repo}/commit/{c_resp['sha']}")


if __name__ == "__main__":
    main()
