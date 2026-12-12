# Independent 4C coils and GPU density LOD

Opt-in modes 12 (50%), 13 (25%) and 14 (independent 4C, 42 knots). No default, author document or runtime gameplay change. Mode 14 constructs distinct phase, period and tangent deviations from the source first segment, root normal proxy and low-frequency drift. Every edge length and the first two knots are preserved within floating-point tolerances. Protected groups, pins and other profiles are not regenerated. This is a fixed 42-knot experimental recipe, not general edited-groom interpolation. The existing GPU renderer still rejects attached input. Source token includes eligible parents and geometry publication; optical and root bakes use the entire active source. Density LOD modes use the original (not regenerated) source.

## Geometry and visual qualification

Offline OGR1 master, 98,304 fibres, 42 knots each: all accepted; calculation 4.599 s using Blender-bundled NumPy. Max length error 0.633 µm, max edge error 0.118 µm, max turn 81.24°, median normal height 8.779 → 24.432 mm, p95 displacement 28.312 mm. Root and first edge exact. Four Cycles OptiX views 29.71 s. Plates substantially reduced, but the new envelope is noticeably taller and too uniform in places; residual striations remain. No photorealism claim. Sampled nearest-face signed-distance test against posed body: 4096 fibres, 335872 knots/midpoints per version, original 3 fibres/15 samples deeper than 0.1 mm, candidate zero. This does not prove continuous collision or whole-mesh clearance.

Native GDScript mode 14, Godot 4.7.2 Forward+ RTX3060, 18432 fibres, all accepted, 774144 points; coil stage 2.001 s, cold UI 11.760 s, warm 8.09 ms; max length error 0.527 µm, edge error 0.060 µm. 33/33 actual GPU checks, four shaded views plus diagnostic images. Geometry coverage majority front 64.29%, left 84.81%, back 91.09%, top 92.88%. Visible GPU P50 2.617/2.425 ms vs hidden 0.380/0.350 ms, native viewport 798×571 MSAA4. Not matched to full-density offline master nor a production GPU budget. Native full master not yet run.

[Offline master comparison](groom-review/master-4c-independent-coils.jpg) · [Native 18k comparison](groom-review/godot-4c-independent-coils.jpg)

## Projected size LOD

12 mm spatial cells, stable hashed ID priority and proportional interleave. Nested density selections, pins and at least one source per parent preserved; protected count may exceed target. No width inflation. Knot reduction retains exact original knots, endpoint tangents, and pin samples; chord tolerance 0.35/0.7 mm, length loss 1/2%. Unsafe reductions retain all original points. Thresholds 220/100 pixels, ±15% hysteresis; conservative projected source AABB diameter in logical viewport, near-plane/invalid falls back to near. Selector tested, automatic switching not connected: CPU selection/build is too slow. Manual LODs 12/13 available. Full source optical texture retained, no compensation for removed projected coverage.

| Camera | Bounds | Mode | Fibres | Triangles | GPU median total | Switch |
|---|---:|---|---:|---:|---:|---:|
| 0.43 m | 369.45 px | full | 18432 | 1511424 | 3.755 ms | 8.1 ms |
| 0.95 m | 143.66 px | full | 18432 | 1511424 | 2.454 ms | 8.2 ms |
| 0.95 m | 143.66 px | mid | 9216 | 755712 | 2.244 ms | 2437.6 ms |
| 2.10 m | 61.09 px | full | 18432 | 1511424 | 2.036 ms | 584.6 ms |
| 2.10 m | 61.09 px | far | 4608 | 377856 | 1.331 ms | 1415.2 ms |

60 frames each, native 798×571 MSAA4, 25° camera sweep. Mid P95 7.351 ms (transition/pipeline outlier possible); far P95 1.470 vs full 2.342. One run only; no FPS extrapolation. All selected 4C curves refused point thinning; triangle reduction comes exclusively from density. Raw texture+instance bytes 13.566/6.783/3.408 MB (not VRAM). Visible lightening/thinning at medium and far; no production visual acceptance. [Screen comparison](groom-review/gpu-lod-screen.jpg).

CPU LOD 35/35, source cache 23/23, Studio 24/24; GPU coils 33/33 and LOD screen 21/21. Initial probe had typed-array assignment error; fixed and reran successfully. Manual modes only; old renderer remains default. Next: cache/prebuild bounded LODs and coverage-preserving representation, refine volume distribution and regional shape for 4C, then shadows/temporal stability and physics. Do not iterate indefinitely on a single texture. H2 partial and H3 in progress.

## Reproduction

Use prior OGR1 master at `build/human/groom-backend-audit/studio-master-4c/oracle` (repo root), Blender `--python-exit-code 1 --python tools/human/groom/groom_coil_regeneration_experiment.py -- --input <oracle> --output <new dir>`; render using existing Cycles oracle. Sample clearance with `check_coil_body_clearance.py -- --input <original> --candidate <new> --output <json>` inside Blender. In Godot, `OSTRAVON_HUMAN_CAPTURE_DIR=<absolute dir> godot --path . --rendering-method forward_plus --script tests/human_groom_gpu_ribbon_studio_probe.gd -- --coils --profile=9 --oracle` or `--profile=9 --lod-comparison`. Headless direct and LOD CPU suites in scenarios.txt.
