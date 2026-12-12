# Groom Studio — resident GPU LODs and complementary density

## Resident cache

Opt-in original GPU ribbon modes 11–13 retain at most three render nodes for a single source token, parent and variation. Cache preflight counts exact padded RGBA32F atlas and instance buffer bytes, including staging peak, capped at 128 MiB. This is not a driver VRAM cap; mesh resources, driver overhead and transient CPU arrays are excluded. Explicit prewarm stages detached nodes and publishes only after all builds succeed. The backend releases expired generations before replacement. Near borrows original geometry without spatial sorting. A strict cached switch returns false on miss, and performs no selection, packing, source rebuild, guide rebuild or optical bake. Exactly one ribbon node visible; material synchronization on activation. UI manual switching uses strict path where available, ordinary build on miss. A button explicitly prepares all three levels. No automatic runtime LOD, no author edits, no default change; mode 14 still uses the regenerated source independently.

## Complementary volume prototype

Separate opt-in Forward+ checkbox in reduced modes. Existing full-source isotropic 3D density is multiplied by removed population fraction (not an exact residual bake), integrated with 32 midpoint samples along a body-local ray clipped to the volume AABB and nearest opaque depth, reverse-Z. Alpha = 1-exp(-tau); unshaded constant pigment, no directional scattering. No fiber widening. It is not a shadow solution. Transparent depth is not represented; silhouette spill and smooth appearance are visible. Only one volume node, hidden in full mode and released with source changes. The switch-only path refuses to build if an enabled complement has not been prepared. Do not activate by default. Camera-inside and orthographic ray construction designed but not GPU-qualified in this test.

## Final real GPU qualification

Godot 4.7.2 Forward+, RTX3060, 18,432 original 4C curves, 798x571 native MSAA4. Prewarm additional two levels 3723.242 ms; 23,756,800 raw bytes total (13,565,952 near, 6,782,976 mid, 3,407,872 far). 12 warmed UI switches with one drawn frame per switch, p50 CPU 0.381 ms, max/p95 0.504 ms; wall from switch start to frame_post_draw p50 3.170 ms, max/p95 5.495 ms. Initial cache-only path that still traversed normal Studio preparation measured 8.012 ms median. Cold switches previously measured 2.44 s and 1.42 s on this fixture. The explicit prewarm time remains an authoring-time cost, not a streaming budget. No actual gameplay/frame-rate claim.

| Projected bounds | Fibers | Reference GPU p50/p95 | Reduced p50/p95 | Volume p50/p95 |
|---|---:|---:|---:|---:|
| 143.66 px (0.95 m) | 9216 | 1.489 / 1.657 ms | 0.790 / 1.027 ms | 0.830 / 1.090 ms |
| 61.09 px (2.1 m) | 4608 | 1.440 / 1.575 ms | 0.531 / 0.741 ms | 0.544 / 0.783 ms |

60 frames per condition, 25-degree camera sweep, one final run, no paired randomization. Earlier GPU run had larger absolute times, so use within-run comparison only. Volume adds 0.040/0.013 ms p50 in final run, not a general cost estimate.

Matched front/left captures against 100% and bare-body reference with unchanged scalp backing. Metric normalized full-frame display RGB error = sum(abs(candidate-reference))/sum(abs(reference-bare)); not optical depth nor perceptual validation. Complement improved distant error modestly but worsened mid and caused visible spill, so not selected for production.

| Distance/view | Reduced error | Complement error | Relative effect sum reduced / complement |
|---|---:|---:|---:|
| 0.95m/front | 0.225 | 0.371 | 0.834 / 1.127 |
| 0.95m/left | 0.308 | 0.452 | 0.722 / 0.878 |
| 2.1m/front | 0.452 | 0.422 | 0.602 / 1.117 |
| 2.1m/left | 0.567 | 0.524 | 0.455 / 0.854 |

[Actual rendered comparison (labeled crops/zoom)](groom-review/gpu-lod-volume-ab.jpg). The candidate is too uniform, especially mid; missing angular scattering and spatial support matter. Avoid tuning constant color to force the metric. Next use a coverage-preserving representation with proper directional appearance, then qualify temporal changes and shadowing. H2 partial, H3 in progress, no automatic transition or game integration yet.

Tests: cache 27/27, volume 22/22, Studio 32/32, LOD 35/35, final GPU 89/89, import exit 0. No other branches or gameplay changes.

Reproduction: from Godot project, set OSTRAVON_HUMAN_CAPTURE_DIR to an absolute new folder and run `godot --path . --rendering-method forward_plus --script tests/human_groom_gpu_ribbon_studio_probe.gd -- --profile=9 --lod-cache-comparison`; run `python3 tools/human/groom/analyze_lod_coverage.py --input <folder> --sheet <jpg>`. Final raw images/manifests locally ignored in `build/human/groom-backend-audit/studio-lod-cache-4c-final/` relative to repo root. Only compact review sheet tracked.
