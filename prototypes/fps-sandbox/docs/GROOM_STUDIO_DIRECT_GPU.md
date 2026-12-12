# Groom Studio — direct GPU renderer and independent visual reference

## Studio integration

The new opt-in mode 11 (`Rubans GPU · courbes originales (exp.)`) uses a source-only publication in `scalp_strand_preview.gd`. The source pipeline returns exact curves, widths, parent and pin metadata with a positive local token. The token authorizes optical and coverage bakes; null mesh is never an authorization. Dictionaries are read-only, cached source stages are reused, and invalidation/next successful publication expires the token. No ArrayMesh of tubes is created. The shared strip is GPU-expanded by MultiMesh; child nodes live under the existing `fiber_node` visibility container. The material panel exposes the advanced ribbon material, synchronized on material-only changes, without overwriting the user's historical shader selection. Historic LOD selection and renderer defaults remain unchanged. The static ribbon implementation still rejects attached/pinned input and the UI falls back to the historical renderer; no shadow, dynamic simulation, mobile or temporal qualification yet.

## Master 4C

Godot 4.7.2, RTX 3060 Forward+, neutral 120 mm 4C, same source setup as historical master. 98,304 fibres, 42 knots each (4,128,768 points), 8,060,928 triangles, 8,257,536 logical vertices, one shared strip group. Zero omitted roots. 72,351,744 bytes of raw texture/instance data (not VRAM), no tube mesh. Cold UI activation 46,663.875 ms, source pipeline 43,493.906 ms, ribbon assembly 3,131.441 ms, warm exact UI rebuild 12.511 ms. Optical bake additionally 9,679 ms; 40³, 3,983,214 samples, same 38.47% encoded mass loss as before. Root backing all 98,304. The master is still an authoring/reference fixture, not a game LOD. Logical vertex cap is the source limit 98,304 × 64 points × 2, not the historical tube cap.

| Metric | Historical mode 7 | Direct ribbon |
|---|---:|---:|
| Points per 4C fibre | 16 | 42 |
| Triangles | 8,847,360 | 8,060,928 |
| Frontal dense majority | 97.11% | 99.43% |
| Frontal whole scalp majority | 79.13% | 81.39% |
| Left | 95.99% | 98.02% |
| Back | 97.90% | 99.87% |
| Top | 98.31% | 99.81% |

Four views at 798×571, spatial 200%, MSAA4; native MSAA4 timings separately, two 60-frame pairs in opposite order (240 measurements). Visible GPU medians 6.139/6.132 ms, hidden medians 0.367/0.349 ms, paired marginal median 5.7775 ms. First hidden P95 9.304 ms indicates a possible stale/pipeline transition, so do not generalize tails. No direct historical runtime A/B timing on this exact master. 31/31 GPU assertions, 16 PNG. Initial headless direct mode test 12/12, 3,072 sources, 1.641 s cold and 5.957 ms warm; source-cache fixture 23/23, including pinned source preservation, optical/backing cache and historical mesh transition. The master passes functional geometry and coverage gates only.

## Independent Cycles reference

`export_groom_oracle.gd`: OGR1 binary original positions and per-knot physical radius (same seeded width and taper as GPU), original IDs/width/tone/pins, posed CPU-skinned body vertices/indices/UV, texture, camera transforms and projection, directions/colors/energies of the studio lighting. `render_groom_oracle.py` validates accounting and builds native Blender Curves (no resampling in interchange), independent Principled Hair BSDF, 24 samples + denoising, round curves, OptiX on RTX3060. Actual source lengths 11393.6545596 m in Godot and 11393.6545602 m read in Python; 98,304 curves and 4,128,768 knots, body 14,517 vertices / 26,756 triangles. Four views at 798×571, ~28.73 s setup + renders. Body eye/accessory meshes absent, skin simplified, light energy units/color management not matched; no Godot root backing or density proxy. Not a calibrated pixel comparison or proof of photorealism. The visible large patches exist in both Godot and independent Cycles, hence correcting only shading cannot solve them.

[Actual master comparison — historical tubes / direct GPU / Cycles](groom-review/master-4c-gpu-cycles.jpg)

## Bounded phase experiment (not adopted)

`groom_coil_phase_experiment.py` works directly on exported, unpinned, uniform 42-knot 4C fixture. Low-pass centerline over 7 knots, rotate transverse residual around local estimated axis with deterministic per-ID phase, ramp after first segment; restore total arc length around fixed second knot. Reject if maximum displacement >6 mm, edge ratio outside 0.35–2.0, invalid geometry or length error >2 µm before float32 conversion. Source/pin/radius/ID metadata remains in the interchange; source author untouched. 25,412/98,304 candidates passed (25.85%), 72,892 kept exactly. Root and first edge byte-identical; maximum length error 0.547 µm, maximum displacement 6.0 mm, p95 3.715 mm, edge ratios 0.350–2.000. Processing 1.84 s using Blender-bundled NumPy (system Python lacks NumPy); Cycles four views ~29.88 s. Local patch boundaries softened but persistent; no sufficient structural visual improvement, not adopted. No body collision qualification. The fast offline A/B avoids regenerating 98k roots or meshes each time. Do not iterate endlessly on this residual rotation; investigate parent/guide macro shape, phase-aware generation and source spatial occupancy first.

[Actual phase comparison](groom-review/master-4c-phase-ab.jpg)

## Next implementation order

H2/H3 parallel: qualify source distribution (parent boundaries, phase-correlated clones and clump influence) with oracle and quick offline A/B, generate per-fibre procedural curls around an interpolated low-frequency guide axis while preserving first edges, pins, length and collision constraints. In parallel test projected size LOD and direct path on 1/3A/4C, then temporal coverage, shadows and game scene budgets. The source pipeline (43.49 s including 18.07 s micro-clump and 10.77 s flow) is the authoring bottleneck now, so cache and/or parallel/native generation before further GPU mesh micro-optimizations. Do not use the 98k master as runtime default. Retain historical renderer and candidate side by side until attachment, motion, LOD, platform tests.

## Reproduction

From the Godot project:

```sh
OSTRAVON_HUMAN_CAPTURE_DIR=/absolute/new/master godot --path . --rendering-method forward_plus --script res://tests/human_groom_gpu_ribbon_studio_probe.gd -- --master --profile=9 --oracle
godot --headless --path . --script res://tests/human_groom_gpu_ribbon_studio_probe.gd -- --cpu
godot --headless --path . --script res://tests/human_groom_scalp_source_cache_test.gd
blender -b --factory-startup -t 6 --python-exit-code 1 --python tools/human/groom/render_groom_oracle.py -- --input /absolute/new/master/oracle --output /absolute/new/master/cycles --views Front Left Back Top --samples 24 --device OPTIX
blender -b --factory-startup -t 4 --python-exit-code 1 --python tools/human/groom/groom_coil_phase_experiment.py -- --input /absolute/new/master/oracle --output /absolute/new/master/phase-oracle --strength 1.0
# Render phase-oracle using the preceding Cycles command and a distinct output directory.
```

Full local artefacts ignored: `build/human/groom-backend-audit/studio-master-4c/` relative to repo root (manifest, logs, 16 Godot PNG, 8 Cycles PNG, two binary oracle fixtures). Only two compressed contact sheets tracked to share results directly. No external binaries or Blender scene assets added.

Final regression: ribbon 37/37, source cache 23/23, direct Studio 12/12, stage cache 78/78, advanced shader Studio 36/36, layered Studio 20/20; Godot editor import exit 0. Master GPU: 31/31.
