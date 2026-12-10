#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 3 || $# -gt 5 ]]; then
    echo "Usage: $0 nexus|godot|passthrough left|right|front|rear|above|below /absolute/empty/output-dir [floor|none] [true|false]" >&2
    exit 64
fi

mode=$1
direction=$2
output_dir=$3
geometry=${4:-floor}
check_virtual=${5:-false}
tool_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$tool_dir/../../../../.." && pwd)
project=${NEXUS_PROJECT:-"$repo_root/build/audio-native-qualification/nexus/project"}
godot_bin=${GODOT_BIN:-godot}

case "$project" in
    "$repo_root/build/audio-native-qualification/nexus/"*) ;;
    *) echo "NEXUS_PROJECT must be inside the ignored native qualification directory" >&2; exit 64 ;;
esac

case "$mode" in nexus|godot|passthrough) ;; *) echo "Invalid mode: $mode" >&2; exit 64 ;; esac
case "$direction" in left|right|front|rear|above|below) ;; *) echo "Invalid direction: $direction" >&2; exit 64 ;; esac
case "$geometry" in floor|none) ;; *) echo "Invalid geometry: $geometry" >&2; exit 64 ;; esac
case "$check_virtual" in true|false) ;; *) echo "Invalid virtual check: $check_virtual" >&2; exit 64 ;; esac
if [[ $output_dir != /* ]]; then
    echo "Output directory must be absolute: $output_dir" >&2
    exit 64
fi
if [[ ! -f $project/project.godot || ! -d $project/addons/nexus_resonance ]]; then
    echo "Prepare isolated Nexus project first: $project" >&2
    exit 66
fi
if [[ -e $output_dir && ( ! -d $output_dir || -n $(ls -A -- "$output_dir") ) ]]; then
    echo "Output directory must be empty: $output_dir" >&2
    exit 73
fi
mkdir -p -- "$output_dir"
cp -- "$tool_dir/nexus_probe.gd" "$project/nexus_probe.gd"
"$godot_bin" --headless --path "$project" -s res://nexus_probe.gd -- \
    "--out=$output_dir" "--mode=$mode" "--direction=$direction" "--geometry=$geometry" "--check-virtual=$check_virtual" 2>&1 | tee "${output_dir}.log"
