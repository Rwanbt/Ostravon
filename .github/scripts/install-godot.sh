#!/usr/bin/env bash
# Installs the pinned Godot editor and its export templates for CI, verifying
# the official SHA-512 sums. Reuses $GODOT_CACHE (restored by actions/cache).
# Prints nothing but the editor path on the last line of GITHUB_OUTPUT.
set -euo pipefail

readonly GODOT_VERSION="4.7.2"
readonly RELEASE_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
readonly EDITOR_ARCHIVE="Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
readonly EDITOR_SHA512="9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65"
readonly TEMPLATES_ARCHIVE="Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
readonly TEMPLATES_SHA512="ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079"

cache="${GODOT_CACHE:?GODOT_CACHE must point to the cached download folder}"
templates_dir="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
mkdir -p "$cache" "$templates_dir"

fetch() {
	local archive="$1" sha512="$2"
	if [[ ! -f "$cache/$archive" ]] || ! echo "$sha512  $cache/$archive" | sha512sum -c --quiet; then
		curl --fail --location --retry 3 --silent --show-error -o "$cache/$archive" "$RELEASE_URL/$archive"
		echo "$sha512  $cache/$archive" | sha512sum -c --quiet
	fi
}

fetch "$EDITOR_ARCHIVE" "$EDITOR_SHA512"
fetch "$TEMPLATES_ARCHIVE" "$TEMPLATES_SHA512"
unzip -q -o "$cache/$EDITOR_ARCHIVE" -d "$cache/editor"
unzip -q -o "$cache/$TEMPLATES_ARCHIVE" -d "$cache/templates"
cp "$cache"/templates/templates/* "$templates_dir/"
editor="$cache/editor/Godot_v${GODOT_VERSION}-stable_linux.x86_64"
chmod +x "$editor"
"$editor" --headless --version
echo "godot=$editor" >> "${GITHUB_OUTPUT:-/dev/stdout}"
