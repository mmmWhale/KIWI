#!/usr/bin/env python3
"""
KIWI GitHub Atomic Sync Utility (Zero Git CLI Dependency)
=========================================================
Pushes the entire KIWI workspace to https://github.com/mmmWhale/KIWI (main)
using GitHub's Git Data REST API (Blobs -> Tree -> Commit -> Ref).

Requirements on your GitHub Fine-Grained Personal Access Token:
  - Repository access: Only select repositories -> mmmWhale/KIWI (or All repositories)
  - Repository permissions -> Contents: Read and write

Usage:
    python Scripts/sync_to_github.py --token <YOUR_GITHUB_TOKEN>
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

WORKSPACE = Path(__file__).resolve().parent.parent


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
        default="fix: resolve Swift syntax/type/Combine/ViewBuilder compiler errors and adopt official iOS 27 iPhone Duo native TabView vertical rail below battery status bar",
        help="Git commit message",
    )
    args = parser.parse_args()

    st, ref = gh_api("GET", f"/repos/{args.owner}/{args.repo}/git/ref/heads/{args.branch}", args.token)
    if st != 200:
        print(f"ERROR reading branch {args.branch} ({st}): {ref}", file=sys.stderr)
        sys.exit(1)
    parent_sha = ref["object"]["sha"]

    files = [
        p for p in sorted(WORKSPACE.rglob("*"))
        if p.is_file() and not p.relative_to(WORKSPACE).as_posix().startswith(".git/") and "__pycache__" not in p.parts
    ]
    print(f"Uploading {len(files)} files to {args.owner}/{args.repo}@{args.branch}...")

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
