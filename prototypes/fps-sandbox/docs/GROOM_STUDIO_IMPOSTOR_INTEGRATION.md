# Groom Studio — signed atlas workflow and multi-character LOD

## Studio workflow

Forward+ only, complete static ribbons (mode 11 or 14, no shadow/volume supplement). In Render, Generate and save LOD atlas captures the 13 head-occluded views of the current source, not a second Studio. Load last LOD atlas verifies the current source and appearance before enabling automatic mode. Default path user://groom_studio_impostor. Atlas capture is explicit and asynchronous, not done during transitions. SHA256 binds sorted IDs, every original packed curve point, widths, pins, parents, radius, visual scale and a snapshot of material, morph, pose and lighting settings. Content-addressed PNG and versioned manifest published last by rename, PNG hash checked before decode. Legacy unsigned diagnostic captures are not accepted by strict Studio loading. Single writer, no cross-process lock or guaranteed fsync; interrupted capture may leave an orphan PNG. Materials, lights and body geometry are snapshotted for the capture; source token and current appearance checked before activating. Geometry/material edits, manual LOD changes, unsupported pose or projection, and physics invalidate playback; original full renderer restored. No persistent automatic default in game.

Controller uses conservative projected local AABB diameter, enters atlas <=65px, leaves >=90px. In the deadband retains the previous state. Updates nearest captured view and checks visibility before hiding full; unsupported directions (below upper hemisphere or no nearby view), invalid camera, mismatched transforms and failed view all return to full. One representation visible; no geometry reconstruction. Controller evaluated every 100 ms in Studio and immediately on orbit input; no angular crossfade. Actual 4C mode 14, 18,432 fibres, Forward+ RTX3060, 798x571 native MSAA4: capture plus load 2804.797 ms; reloading from disk including full source hash 372.959 ms. Atlas 4,326,400 raw bytes. Six camera distances 0.43 / 3.8 / 2.1 / 0.95 / 3.8 / 0.43 m: projected sizes 473.93 / 40.06 / 74.44 / 177.43 / 40.06 / 473.93 px; levels full/atlas/atlas/full/atlas/full. Four transitions, no rebuild. Material change invalidates both resident and persisted atlas; restoring original material permits reload. GPU integration 40/40.

[Studio transitions](groom-review/gpu-studio-impostor-transitions.jpg)

## H5 first multi-character rendering fixture

12 real baked character body meshes cloned from same neutral fixture; body and full MultiMesh resources shared, one shared RGBA atlas texture and independent quad material/view state per actor. No per-actor PNG decoding, no per-frame strand updates. One near character, remaining characters at distant positions; static camera and static bodies, some overlap/partial occlusion. Bodies rendered in neutral reference material (not complete dressed or animated game characters). Same scene across full and automatic conditions. 16 warmup + 60 sampled frames each, single run, native 798x571 MSAA4, Forward+, RTX3060. Visibility changes applied by per-character controller. Times are total viewport GPU render time, not marginal hair cost or frame rate.

| Actors | Full GPU P50/P95 ms | Auto GPU P50/P95 ms | Auto controller CPU P50/P95 ms | Full primitives | Auto primitives |
|---:|---:|---:|---:|---:|---:|
| 4 | 4.362 / 4.816 | 1.238 / 1.432 | 0.106 / 0.169 | 6,152,720 | 1,618,454 |
| 8 | 7.690 / 8.046 | 1.279 / 1.490 | 0.167 / 0.242 | 12,305,440 | 1,725,486 |
| 12 | 11.077 / 11.297 | 1.310 / 1.379 | 0.333 / 0.449 | 18,458,160 | 1,832,518 |

At 12 actors: 11 atlas and 1 full, GPU P50 -88.17%, controller 0.333 ms CPU median total, no rebuild. 2.48 ms creation of all 12 clones once source mesh and atlas were available (not cold asset generation). Verified individual near/far movement switches; source unchanged. GPU 124/124. First attempt aborted on unset shader default boolean when cloning; corrected explicit handling and successful rerun. No claim of 12 independent hairstyles, skinning, moving crowds, game networking, actual MMORPG FPS or GPU memory residency savings: full geometry still resident; shared assets idealized. Visual differences remain at distance; static lighting, approximate depth and nearest-view switching not production-qualified.

[Actual crowd A/B](groom-review/gpu-crowd-lod-ab.jpg)

## Reproduction

From project root, with absolute OSTRAVON_HUMAN_CAPTURE_DIR (new directory):
- `godot --path . --rendering-method forward_plus --script tests/human_groom_studio_impostor_probe.gd -- --profile=9 --coils --lod-cache-comparison`
- `godot --path . --rendering-method forward_plus --script tests/human_groom_crowd_lod_probe.gd -- --profile=9 --coils --lod-cache-comparison --atlas=<first output>/atlas`

CPU signature/publication 23/23, playback 27/27 (with actual legacy atlas available), controller 28/28, capture 13/13. Existing tests remain supported. Local outputs build/human/groom-backend-audit/studio-impostor-integration and crowd-lod-4c-final relative to repo root. H3 integrated experimentally in Studio; H5 first shared-resource rendering test, not gameplay integration. H2 visual realism, full H4 contacts and longer hairstyles, H3 dynamic lighting/view transitions and H5 production character bridge remain open. Next integrate explicit prepared assets into a playable character scene with animated skeletons and multiple distinct groom assets; measure frame time, resource budgets and transitions under actual movement instead of repeating static fixture optimizations.

Final regression: 40/40 Studio ribbon CPU. 295 total successful CPU/GPU assertions across these final runs (13+23+28+27+40+40+124), Godot import clean.
