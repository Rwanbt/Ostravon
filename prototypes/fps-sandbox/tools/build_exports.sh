#!/usr/bin/env bash
# Builds the Linux and Windows demo from one commit, with its version, commit,
# checksums and portable archives. Requires Godot 4.7.2 and its export templates.
# Usage: tools/build_exports.sh /path/to/godot [linux|windows|all] [--release]
# --release refuses a dirty tree (tracked changes or untracked files) so a
# published archive always matches its commit.
set -euo pipefail

godot="${1:?Usage: $0 /path/to/godot [linux|windows|all] [--release]}"
target="${2:-all}"
mode="${3:-}"
project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repository="$(git -C "$project" rev-parse --show-toplevel)"
output="$repository/build/fps-sandbox"
version="$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$project/project.godot")"
commit="$(git -C "$project" rev-parse --short HEAD)"
dirty=""
[[ -z "$(git -C "$project" status --porcelain -- .)" ]] || dirty="-dirty"
if [[ "$mode" == --release && -n "$dirty" ]]; then
	echo "Release export refused: uncommitted changes under $project." >&2
	git -C "$project" status --short -- . >&2
	exit 1
fi
stamp="$version+$commit$dirty"

export_one() {
	local preset="$1" folder="$2"
	rm -rf "${output:?}/$folder"
	mkdir -p "$output/$folder"
	"$godot" --headless --path "$project" --export-release "$preset"
	cat > "$output/$folder/BUILD_INFO.txt" <<INFO
Ostravon FPS Sandbox $stamp
Godot 4.7.2 · $preset · $(date -u +%Y-%m-%dT%H:%M:%SZ)
Touches : Échap pause · F1 calibration · F2 caméra · F4 diagnostic · F11 plein écran
INFO
	(cd "$output/$folder" && sha256sum -- * > SHA256SUMS)
	(cd "$output" && rm -f "ostravon-fps-sandbox-$stamp-$folder.zip" \
		&& zip -qr "ostravon-fps-sandbox-$stamp-$folder.zip" "$folder")
	echo "$preset -> $output/ostravon-fps-sandbox-$stamp-$folder.zip"
}

"$godot" --headless --path "$project" --editor --import > /dev/null 2>&1
if [[ "$target" == all || "$target" == linux ]]; then export_one "Linux" linux; fi
if [[ "$target" == all || "$target" == windows ]]; then export_one "Windows" windows; fi
(cd "$output" && sha256sum -- *.zip > SHA256SUMS)
