#!/usr/bin/env bash
# Builds the dedicated server and the Linux and Windows clients from one commit,
# with version, commit, checksums and archives. Requires Godot 4.7.2 and its
# export templates.
# Usage: tools/build_exports.sh /path/to/godot [server|linux|windows|clients|all] [--release]
# --release refuses a dirty tree (tracked changes or untracked files) so a
# published archive always matches its commit.
# VERSION is the single version source; project.godot must carry the same value.
set -euo pipefail

godot="${1:?Usage: $0 /path/to/godot [server|linux|windows|clients|all] [--release]}"
target="${2:-all}"
mode="${3:-}"
project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repository="$(git -C "$project" rev-parse --show-toplevel)"
output="$repository/build/fps-sandbox"
"$project/tools/check_version.sh"
version="$(tr -d '[:space:]' < "$project/VERSION")"
commit="$(git -C "$project" rev-parse --short=12 HEAD)"
dirty=""
[[ -z "$(git -C "$project" status --porcelain -- .)" ]] || dirty="-dirty"
if [[ "$mode" == --release && -n "$dirty" ]]; then
	echo "Release export refused: uncommitted changes under $project." >&2
	git -C "$project" status --short -- . >&2
	exit 1
fi
stamp="$version+$commit$dirty"
build_info="$project/build_info.json"

# The build identity travels inside the .pck; removed afterwards so the
# checkout stays clean.
trap 'rm -f "$build_info"' EXIT
printf '{"version": "%s", "commit": "%s"}\n' "$version" "$commit$dirty" > "$build_info"

write_build_info() {
	local folder="$1" preset="$2"
	cat > "$output/$folder/BUILD_INFO.txt" <<INFO
Ostravon FPS Sandbox $stamp
Godot 4.7.2 · $preset · $(date -u +%Y-%m-%dT%H:%M:%SZ)
INFO
}

export_client() {
	local preset="$1" folder="$2"
	rm -rf "${output:?}/$folder"
	mkdir -p "$output/$folder"
	"$godot" --headless --path "$project" --export-release "$preset"
	write_build_info "$folder" "$preset"
	echo "Touches : Échap pause · F1 calibration · F2 caméra · F4 diagnostic · F11 plein écran" \
		>> "$output/$folder/BUILD_INFO.txt"
	(cd "$output/$folder" && sha256sum -- * > SHA256SUMS)
	(cd "$output" && rm -f "ostravon-fps-sandbox-$stamp-$folder.zip" \
		&& zip -qr "ostravon-fps-sandbox-$stamp-$folder.zip" "$folder")
	archives+=("ostravon-fps-sandbox-$stamp-$folder.zip")
	echo "$preset -> $output/ostravon-fps-sandbox-$stamp-$folder.zip"
}

# The server archive is a tarball: it keeps the executable bit and extracts
# with coreutils alone on the host.
export_server() {
	local folder=server archive="ostravon-server-$stamp-linux-x86_64.tar.gz"
	rm -rf "${output:?}/$folder"
	mkdir -p "$output/$folder"
	"$godot" --headless --path "$project" --export-release "Linux Server"
	write_build_info "$folder" "Linux Server"
	(cd "$output/$folder" && sha256sum -- * > SHA256SUMS)
	tar -C "$output" -czf "$output/$archive" "$folder"
	archives+=("$archive")
	echo "Linux Server -> $output/$archive"
}

case "$target" in
	server|linux|windows|clients|all) ;;
	*) echo "Unknown target: $target" >&2; exit 2 ;;
esac
wants() { [[ "$target" == all || " $* " == *" $target "* ]]; }

"$godot" --headless --path "$project" --editor --import > /dev/null 2>&1
archives=()
if wants server; then export_server; fi
if wants linux clients; then export_client "Linux Client" linux; fi
if wants windows clients; then export_client "Windows Client" windows; fi
(cd "$output" && sha256sum -- "${archives[@]}" > SHA256SUMS)
