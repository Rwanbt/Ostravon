#!/usr/bin/env python3
"""Writes manifest.json and SHA256SUMS for a release folder.

The manifest is the deploy contract read by infrastructure/deployment/
ostravon-deploy.sh: channel, source branch and build number decide whether a
server may install it. It is signed by the release workflow (cosign keyless).
"""
import argparse
import hashlib
import json
import pathlib
import sys

SCHEMA = 1
CHANNEL_BRANCHES = {"dev": "dev", "stable": "main"}
CHUNK_BYTES = 1 << 20


def sha256_of(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(CHUNK_BYTES), b""):
            digest.update(chunk)
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("folder", type=pathlib.Path)
    for name in ("channel", "release-id", "version", "commit", "ref", "author",
                 "created-at", "workflow"):
        parser.add_argument(f"--{name}", required=True)
    parser.add_argument("--build-number", type=int, required=True)
    args = parser.parse_args()

    if args.channel not in CHANNEL_BRANCHES:
        print(f"Unknown channel {args.channel}", file=sys.stderr)
        return 1
    expected_branch = f"refs/heads/{CHANNEL_BRANCHES[args.channel]}"
    if args.channel == "dev" and args.ref != expected_branch:
        print(f"dev releases come from {expected_branch}, not {args.ref}", file=sys.stderr)
        return 1
    if args.channel == "stable" and not (args.ref == expected_branch or args.ref.startswith("refs/tags/v")):
        print(f"stable releases come from main or a v* tag, not {args.ref}", file=sys.stderr)
        return 1

    archives = sorted(p for p in args.folder.iterdir()
                      if p.is_file() and p.name.endswith((".tar.gz", ".zip")))
    if not any(p.name.startswith("ostravon-server-") for p in archives):
        print("No server archive in the release folder", file=sys.stderr)
        return 1
    assets = [{"name": p.name, "sha256": sha256_of(p), "size": p.stat().st_size} for p in archives]
    manifest = {
        "schema": SCHEMA, "channel": args.channel, "release_id": args.release_id,
        "version": args.version, "commit": args.commit, "ref": args.ref,
        "author": args.author, "created_at": args.created_at,
        "build_number": args.build_number, "workflow": args.workflow, "assets": assets,
    }
    (args.folder / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    lines = [f"{a['sha256']}  {a['name']}" for a in assets]
    lines.append(f"{sha256_of(args.folder / 'manifest.json')}  manifest.json")
    (args.folder / "SHA256SUMS").write_text("\n".join(lines) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
