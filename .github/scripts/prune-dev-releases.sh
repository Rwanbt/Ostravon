#!/usr/bin/env bash
# Deletes dev-* pre-releases (and their tags) beyond the newest N.
set -euo pipefail

keep="${1:?Usage: $0 <releases to keep>}"
mapfile -t stale < <(gh release list --limit 200 --json tagName,isPrerelease,createdAt \
	--jq '[.[] | select(.isPrerelease and (.tagName | startswith("dev-")))]
		| sort_by(.createdAt) | reverse | .['"$keep"':][] | .tagName')
for tag in "${stale[@]}"; do
	echo "Deleting old dev pre-release $tag"
	gh release delete "$tag" --yes --cleanup-tag
done
