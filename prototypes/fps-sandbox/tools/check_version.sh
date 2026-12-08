#!/usr/bin/env bash
# Fails when project.godot's config/version differs from VERSION, the single
# version source read by the build, the release workflows and the deploy script.
set -euo pipefail

project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
expected="$(tr -d '[:space:]' < "$project/VERSION")"
actual="$(sed -n 's/^config\/version="\(.*\)"$/\1/p' "$project/project.godot")"
if [[ ! "$expected" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]]; then
	echo "VERSION '$expected' is not a dotted numeric version." >&2
	exit 1
fi
if [[ "$expected" != "$actual" ]]; then
	echo "VERSION ($expected) and project.godot config/version ($actual) differ." >&2
	exit 1
fi
echo "Version $expected"
