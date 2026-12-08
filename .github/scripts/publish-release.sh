#!/usr/bin/env bash
# Creates the GitHub release for $RELEASE_ID from a folder holding the archives,
# manifest.json, its sigstore bundle and SHA256SUMS. Never overwrites: an
# existing release with that id fails the job (stable releases are immutable).
set -euo pipefail

folder="${1:?Usage: $0 <release folder>}"
: "${RELEASE_ID:?}" "${CHANNEL:?}" "${VERSION:?}" "${GITHUB_SHA:?}"

if gh release view "$RELEASE_ID" > /dev/null 2>&1; then
	echo "Release $RELEASE_ID already exists; releases are never replaced." >&2
	exit 1
fi
flags=(--target "$GITHUB_SHA" --title "$RELEASE_ID ($CHANNEL, $VERSION)" --verify-tag=false)
if [[ "$CHANNEL" == dev ]]; then
	flags+=(--prerelease --latest=false --notes "Dev build of ${GITHUB_SHA} (channel dev).")
else
	flags+=(--latest --notes "Stable build $VERSION of ${GITHUB_SHA} (channel stable).")
fi
gh release create "$RELEASE_ID" "${flags[@]}" "$folder"/*
