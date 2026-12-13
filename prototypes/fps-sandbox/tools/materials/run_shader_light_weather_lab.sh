#!/usr/bin/env bash
# Keep the review runtime in sync with the current game without editing masters.
set -euo pipefail
renderer=forward_plus
if [[ "${1:-}" == --renderer ]]; then
    renderer="${2:-}"
    case "$renderer" in forward_plus|mobile|gl_compatibility) ;; *) printf 'Unsupported renderer: %s\n' "$renderer" >&2; exit 2 ;; esac
    shift 2
fi
project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
repository="$(git -C "$project" rev-parse --show-toplevel)"
base="$project/.godot/material-compressed-review"
seed="$base/game-runtime-linux-p5"
revision="$(git -C "$project" rev-parse --short HEAD)"
runtime="$base/game-runtime-linux-integrated-$revision"
if [[ ! -f "$seed/runtime_manifest.json" ]]; then
    printf '%s\n' 'Local material review library is missing; prepare it with prepare_game_runtime_review.py.' >&2
    exit 1
fi
if [[ ! -f "$runtime/.godot/shader-lab-ready" ]]; then
    if [[ -e "$runtime" ]]; then
        printf 'Incomplete review runtime: %s\nUse a fresh revision or move this incomplete directory before retrying.\n' "$runtime" >&2
        exit 1
    fi
    PYTHONDONTWRITEBYTECODE=1 python3 "$project/tools/materials/prepare_game_runtime_review.py" --source "$seed" --out "$runtime" --target linux
    # The industrial stage also needs the four pinned realism review materials.
    # Copy only the named manifest/maps; the scene verifies every content hash.
    realism_source="$seed/assets/materials/realism_review"
    realism_target="$runtime/assets/materials/realism_review"
    mkdir -p "$realism_target"
    cp -- "$realism_source/review_manifest.json" "$realism_target/"
    for id in clay_plain concrete_fine concrete_cast mortar_lime; do
        mkdir -p "$realism_target/$id"
        cp -- "$realism_source/$id/manifest.json" "$realism_target/$id/"
        for map in albedo normal orm depth; do
            cp -- "$realism_source/$id/$map.png" "$realism_source/$id/$map.png.import" "$realism_target/$id/"
        done
    done
    # The current game may contain Terrain3D-backed scenes. Copy only the
    # versioned addon, not arbitrary local editor plugins or credentials.
    if git -C "$repository" cat-file -e HEAD:prototypes/fps-sandbox/addons/terrain_3d 2>/dev/null; then
        git -C "$repository" archive HEAD prototypes/fps-sandbox/addons/terrain_3d | tar --strip-components=2 -xf - -C "$runtime"
    fi
    mkdir -p "$runtime/.godot/c5-tmp" "$runtime/.godot/user-data"
    TMPDIR="$runtime/.godot/c5-tmp" XDG_DATA_HOME="$runtime/.godot/user-data" godot --headless --path "$runtime" --editor --import > "$runtime/.godot/shader-lab-import.log" 2>&1
    if grep -qE 'SCRIPT ERROR|^ERROR:' "$runtime/.godot/shader-lab-import.log"; then
        printf 'Review import failed: %s\n' "$runtime/.godot/shader-lab-import.log" >&2
        exit 1
    fi
    touch "$runtime/.godot/shader-lab-ready"
fi
mkdir -p "$runtime/labs/shader_light_weather_lab" "$project/.local_profiles/shader-light-weather" "$runtime/.godot/c5-tmp" "$runtime/.godot/user-data"
cp -- "$project"/labs/shader_light_weather_lab/*.gd "$project"/labs/shader_light_weather_lab/*.tscn "$runtime/labs/shader_light_weather_lab/"
cp -- "$project"/systems/lighting/cinematic_*.gd "$project"/systems/lighting/cinematic_*.gdshader "$project"/systems/lighting/cinematic_*.gdshaderinc "$runtime/systems/lighting/"
cp -- "$project"/systems/materials/architecture/{climate_wetness.gdshaderinc,realism_surface.gdshader,painted_metal_wear.gdshader,architectural_trim.gdshader} "$runtime/systems/materials/architecture/"
cp -- "$project/systems/materials/terrain/terrain_textured.gdshader" "$project/systems/materials/terrain/puddle_ripples.gdshaderinc" "$project/systems/materials/terrain/snow_relief.gdshaderinc" "$runtime/systems/materials/terrain/"
cp -- "$project/labs/material_lab/cinematic_landscape_playable.gd" "$project/labs/material_lab/material_realism_scene.gd" "$runtime/labs/material_lab/"
cp -- "$project/ui/menus/main_menu.gd" "$runtime/ui/menus/"
export OSTRAVON_SHADER_LAB_PROFILE_DIR="$project/.local_profiles/shader-light-weather"
export TMPDIR="$runtime/.godot/c5-tmp" XDG_DATA_HOME="$runtime/.godot/user-data"
if [[ "${1:-}" == --check ]]; then
    godot --headless --path "$runtime" --check-only --script res://ui/menus/main_menu.gd
    exec godot --headless --path "$runtime" --check-only --script res://labs/shader_light_weather_lab/shader_light_weather_lab.gd
fi
exec godot --path "$runtime" --rendering-method "$renderer" res://ui/menus/main_menu.tscn "$@"
