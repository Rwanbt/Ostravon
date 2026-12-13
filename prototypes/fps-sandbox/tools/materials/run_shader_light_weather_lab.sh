#!/usr/bin/env bash
# Launch the existing qualified local runtime without copying the material library.
set -euo pipefail
project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
runtime="$project/.godot/material-compressed-review/game-runtime-linux-p5"
if [[ ! -f "$runtime/project.godot" || ! -f "$runtime/runtime_manifest.json" || ! -d "$runtime/.godot/imported" ]]; then
    printf '%s\n' 'Local imported material review runtime is missing; prepare it with prepare_game_runtime_review.py.' >&2
    exit 1
fi
mkdir -p "$runtime/labs/shader_light_weather_lab" "$project/.local_profiles/shader-light-weather" "$runtime/.godot/c5-tmp"
cp -- "$project"/labs/shader_light_weather_lab/*.gd "$project"/labs/shader_light_weather_lab/*.tscn "$runtime/labs/shader_light_weather_lab/"
cp -- "$project"/systems/lighting/cinematic_*.gd "$project"/systems/lighting/cinematic_*.gdshader "$project"/systems/lighting/cinematic_*.gdshaderinc "$runtime/systems/lighting/"
cp -- "$project"/systems/materials/architecture/{climate_wetness.gdshaderinc,realism_surface.gdshader,painted_metal_wear.gdshader,architectural_trim.gdshader} "$runtime/systems/materials/architecture/"
cp -- "$project/labs/material_lab/cinematic_landscape_playable.gd" "$runtime/labs/material_lab/"
cp -- "$project/ui/menus/main_menu.gd" "$runtime/ui/menus/"
export OSTRAVON_SHADER_LAB_PROFILE_DIR="$project/.local_profiles/shader-light-weather"
export TMPDIR="$runtime/.godot/c5-tmp"
if [[ "${1:-}" == --check ]]; then
    exec godot --headless --path "$runtime" --check-only --script res://labs/shader_light_weather_lab/shader_light_weather_lab.gd
fi
exec godot --path "$runtime" --rendering-method forward_plus "$@"
