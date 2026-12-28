# Human foundation — technical qualification (issue #63)

The GLB contains the MakeHuman/MPFB 2.0.18 core body topology and derived morph
targets, with its game-engine deformation rig and fitted facial parts. Source assets are CC0-1.0:
https://static.makehumancommunity.org/about/license.html
and https://www.makehumancommunity.org/mpfb/faq/use_in_closed_source.html.
The GPL-3.0-or-later Blender extension is an external authoring tool, not
distributed with the game. No third-party contributed asset is included here.
The generated manifest records the pinned extension and GLB digest.

The authoring and runtime Blender files are generated locally, not committed.
The first retains the complete MPFB mesh and helpers; the second retains the
exported shape keys, fitted face parts and rig with helper geometry removed.
The GLB retains its diffuse material; the lab binds a separate parametric skin shader.

## Reproduce

Install and enable official MPFB 2.0.18 from
https://extensions.blender.org/add-ons/mpfb/versions/ (Blender 5.3 tested).
The system assets pack required for the facial parts and diffuse texture is CC0:
https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html.
Its downloaded ZIP SHA-256 is
`b542127a8e25547c7c29c19f2d1d2adb9a664c80396ecd694095dbc8028a0107`.
The manifest records the exact source paths, fitting morphs and neutral
reference error for the eyes, brows, lashes, teeth and skin diffuse texture.

Run from the FPS Sandbox directory, with a writable local build directory:

```sh
blender -b --python-exit-code 1 --python tools/human/export_foundation.py -- \
  --output assets/characters/human --source ../../build/human/human_foundation.blend
godot --headless --editor --import
godot --headless --fixed-fps 60 --script res://tests/human_foundation_test.gd
godot res://labs/character_lab/character_lab.tscn
```

The lab has 155 anatomical controls and 294 body morph targets. Paired
targets interpolate from neutral to either endpoint, while one-sided head
and ear shapes interpolate from neutral to their positive endpoint. A
canonical Python catalog generates the GDScript metadata and GLB manifest.
The editor has grouped controls, regional search, optional bilateral
symmetry, central asymmetry, body and face views, and preview rotation.
Four independently fitted facial meshes include 238 additional morph
buffers in total. Appearance controls cover skin tint, two independent iris
colors, iris and pupil size per eye, brow/lash color and opacity.
Local DNA v8 migrates v1 through v7 records and does not change FPS gameplay or
player preferences.
The capture script requires a real renderer, an isolated user data directory,
and `OSTRAVON_HUMAN_CAPTURE_DIR` set to an absolute writable directory:

```sh
godot --script res://tools/human/capture_character_lab.gd
```

## Parametric skin

The legacy Character Lab exposes 303 controls (155 anatomical, 10 face appearance, 24
surface settings, 113 grooming settings and the global skin tone). The skin shader uses the original
CC0 diffuse map, packed anatomical and detail masks, tangent-space pore and
wrinkle normal maps, independent lip pigmentation, roughness and SSS.
One adjustable mole and one adjustable scar are anchored in the face UV atlas.
Freckle and wrinkle patterns are procedural approximations, not measured scans.
Source masks and generated files are fingerprinted in skin/skin_detail_manifest.json.
The bundled MPFB graphical asset license is CC0:
https://download.makehumancommunity.org/mpfb/faq/is_it_really_free.html

Reproduce maps (Python with Pillow, MPFB 2.0.18 texture directory):

```sh
python3 tools/human/generate_skin_details.py --mpfb-textures /path/to/mpfb/data/textures --output assets/characters/human/skin
godot --headless --editor --import
godot --rendering-method forward_plus --script res://tools/human/capture_skin_lab.gd
python3 tools/human/compare_skin_captures.py "$OSTRAVON_HUMAN_CAPTURE_DIR"
```

Use the fixed 1280x720 resolution and an isolated user data directory for
capture comparison. Packed data textures disable alpha-border correction
and enable mipmaps. Normal maps and masks are shared across characters.

## Procedural grooming

The scalp, beard and moustache are separate generated meshes, with independent
continuous controls. Blender samples 3560 barycentric roots from the canonical
body triangles (2200 scalp, 1000 beard, 360 moustache). The OHR1 root table
contains 294 individually compressed morph blocks; active morphs reconstruct
positions and approximate normals. The source manifest records the foundation
GLB digest and root quantization error. The scalp and facial UV shadows use
the corresponding anatomical grooming regions. Color changes update the
materials without rebuilding geometry. Pre-v5 DNA migrates with zero density;
v5 records preserve their existing values and initialize the new controls.

The 23 starter recipes (10 hair, 7 beard, 6 moustache, including shaved
states) initialize continuous values rather than selecting fixed meshes.
Independent front/crown/back lengths, fade, central strip, fringe, direction,
cheek and neck contours, chin/side lengths, goatee/patch and moustache tips
modify real generated geometry. All three zones remain independent.
The lab uses a thumbnail atlas generated from actual reference renders.

Reproduce the root table using the generated runtime Blender source:

```sh
blender -b ../../build/human/human_foundation.blend --python-exit-code 1 \
  --python tools/human/generate_hair_roots.py -- \
  --output assets/characters/human/hair \
  --foundation-manifest assets/characters/human/human_foundation.json
python3 tools/human/generate_hair_texture.py --output assets/characters/human/hair
godot --headless --editor --import
godot --rendering-method forward_plus --script res://tools/human/capture_hair_lab.gd
godot --rendering-method forward_plus --script res://tools/human/capture_groom_lab.gd
python3 tools/human/generate_groom_thumbnails.py "$OSTRAVON_HUMAN_CAPTURE_DIR" assets/characters/human/hair/groom_thumbnails.png
```

The current groom is a static editor prototype, not a production hair simulation.
Two crossed tapered ribbons per root use 8–48 segments depending on the
texture and length. The absolute upper bound is 683520 triangles before
filtering, so this is not yet a production runtime budget. The generated hair
follows the head pose. There is no full mesh collision, independent strand physics, helmet
fitting, or LOD yet. Long hairstyles and extreme morph combinations may intersect
the body. The groom shader uses synthetic strand coverage, and the visible
result remains stylized. The raw .bin/.json data must be included explicitly
in future packaged builds; the existing export presets have not been changed.

## Texture, drape and grooming sculpture (v7)

The 10 natural texture profiles (1, 2A–2C, 3A–3C, 4A–4C) are separately
selectable for scalp, beard and moustache. They are artistic geometric
profiles (wave radius, pitch, planar/coil blend, axial shrink), not measured
physical hair properties. The centerline generator uses sampled 3D loops,
parallel-transported frames and adaptive subdivision. Weight, gravity,
stiffness, curl size, lock coherence, frizz, forward drape, front split and
sweep modify the actual generated guide geometry. Thickness remains a ribbon
width control. A haircut recipe normally preserves the selected natural
texture; the explicitly named Curly crop sets 3B. Choosing a new recipe
resets the region's sculpt edits and shape fields.

Seven scalp regions expose midpoint and tip handles with 42 persisted axes.
The viewport Sculpt toggle enables projected mouse dragging; the XYZ sliders
provide precise depth adjustment. Comb/trim/grow brushes work on all three
hair zones, picking samples from the generated centerlines. Each stroke is
root-index anchored with a 1–8 cm radius, bounded offset and length delta.
Falloff is evaluated in canonical rest space so strokes follow morphological
changes; there are at most 64 total strokes, with per-zone undo/clear. Root
indices require the same pinned root table. These tools are regional/local
procedural grooming, not arbitrary fiber-by-fiber editing. The static sag and
coarse head clearance are not a physical solver or full collision. Long
strands may still intersect the body, and the synthetic hair cards remain
stylized. No braids, buns, tied hairstyles or runtime hair physics yet.

```sh
godot --headless --fixed-fps 60 --script res://tests/human_groom_texture_test.gd
godot --rendering-method forward_plus --script res://tools/human/capture_groom_texture_lab.gd
python3 tools/human/generate_groom_thumbnails.py "$OSTRAVON_HUMAN_CAPTURE_DIR" assets/characters/human/hair/groom_type_thumbnails.png --types
```

## Adaptive rig and animation preview

The 53 joint heads/tails are reconstructed from the MPFB helper topology
for all 294 body targets. The exported ground candidate table contains 108
vertices that can become the lowest point of the additive morph model.
Godot fits the local rest skeleton and per-instance inverse binds together
for all five skinned meshes, then grounds the unposed body and updates the
hair's head transform. The original bone roll is approximated by a shortest-arc
direction adjustment. The retarget preview transfers the existing mannequin
animation library onto the fitted joint offsets without replacing the FPS
controller or modifying the source animation assets.

```sh
blender -b --python-exit-code 1 --python tools/human/generate_rig_fit.py -- \
  --foundation assets/characters/human/human_foundation.json \
  --output assets/characters/human/rig_fit.json
godot --headless --fixed-fps 60 --script res://tests/human_adaptive_rig_test.gd
godot --headless --fixed-fps 60 --script res://tests/human_groom_test.gd
godot --rendering-method forward_plus --script res://tools/human/capture_rig_lab.gd
```

Qualification covers sampled morphs, neutral inverse binds, ground contact
in rest pose, instance isolation, and 30 clips sampled at five phases.
Animated foot/hand IK, motion contacts, root motion, corrective deformation,
facial bones, gameplay hitboxes and weapon sockets still require qualification.

## Qualification limits

The GLB uses a single body skin surface, 13,380 source body vertices (split at
export for UVs), 26,756 body triangles, 53 bones and 294 body morphs. The neutral body is about
1.659 m high; height is currently a normalized control rather than a calibrated
centimetre measurement. Macro endpoints are generated separately from MPFB
and blended linearly, so combined macro cross-terms, extreme combinations,
clothing fitting, expressions, animated contacts, collisions and animation
fidelity still need qualification. Adaptive rest offsets and rest grounding
are tested for the sampled morph combinations, not every possible combination.
The face part attachment positions were cross-checked against MPFB's neutral
fitting API, and nonzero fitting buffers are tested, but combined extremes
can still cause intersections. The current head bone drives all facial parts;
eye gaze, jaw animation and expressive rigging are not implemented. The iris
shader draws a procedural iris and sclera over the two islands of the grey-eye
UV atlas, with an approximate view-dependent refraction. The transparent cornea
shell only adds specular reflections.
Brows and lashes are single provisional CC0 geometries with tint and opacity,
not procedural strand generators. The PBR skin shader still relies on one
reference diffuse map with baked appearance details; normal maps and facial
marks are synthetic and need artistic qualification. There is one fixed
freckle pattern, one editable mole and one editable scar. Multiple marks,
custom patterns, measured skin maps and mobile rendering remain unqualified.
Blender's exporter limits influences to the four
highest per vertex; the imported weights are normalized, but deformation
quality after pruning has not been evaluated. The body is a development
anatomical base, not an approved production avatar or public character editor.

Before integrating with the existing controller, qualify animation contacts
and deformation, modular clothing, PBR skin, independent gaze and
facial animation, and performance on target platforms. The roughly 75 MiB GLB
is an editor asset, not a per-player network payload; runtime morph baking,
LOD and cache budgets must be qualified before MMORPG integration.
No existing gameplay scripts are changed.


## Shared modular checkpoint

See `docs/adr/0009-human-framework-module-boundaries.md` at repository root
and `prototypes/fps-sandbox/docs/GROOM_STUDIO.md` for module ownership, gates
and experimental worktree commands. V8 wraps the old hair payload inside a
versioned GroomDocument (format legacy_v7), preserving all V7 values/strokes.
The animation lab starts the same body without a concrete grooming backend:

```sh
godot res://labs/animation_lab/animation_lab.tscn
```

Both labs use an independent orbit camera: right drag, middle drag, wheel,
front/left/right/back/top/bottom views. The legacy groom is retained as a
known-defective comparison baseline, not an accepted production asset.
Human lab resources and tools are excluded from the existing client/server
release exports; these source labs remain available in Godot Editor.
