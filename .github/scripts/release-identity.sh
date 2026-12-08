#!/usr/bin/env bash
# Prints release_id and version (GITHUB_OUTPUT format) for a channel, and
# refuses refs that may not publish it: dev <- refs/heads/dev; stable <-
# refs/heads/main, or a tag v<VERSION> whose commit is on main.
set -euo pipefail

channel="${1:?Usage: $0 <dev|stable>}"
version="$(tr -d '[:space:]' < prototypes/fps-sandbox/VERSION)"
short="$(git rev-parse --short=12 HEAD)"
ref="${GITHUB_REF:?GITHUB_REF is required}"

case "$channel:$ref" in
	dev:refs/heads/dev) release_id="dev-$short" ;;
	stable:refs/heads/main) release_id="v$version-$short" ;;
	stable:refs/tags/v*)
		tag="${ref#refs/tags/}"
		if [[ "$tag" != "v$version" ]]; then
			echo "Tag $tag does not match VERSION $version." >&2
			exit 1
		fi
		git fetch --quiet origin main
		if ! git merge-base --is-ancestor HEAD origin/main; then
			echo "Tag $tag is not on main." >&2
			exit 1
		fi
		release_id="$tag" ;;
	*) echo "Channel $channel may not publish from $ref." >&2; exit 1 ;;
esac
echo "release_id=$release_id"
echo "version=$version"
