# Groom Studio — coverage selection, temporal sampling and opaque shadows

## Coverage-aware selection (offline comparator)

`scalp_gpu_coverage_lod.gd` preserves the old selector's exact 12 mm root cell quotas, parent representatives and pins. It chooses Far first, then Mid, giving nested subsets. Each disjoint candidate group has at most four evaluated strands. The gain is newly occupied 5 mm bins on XY/XZ/YZ planes, sampled at up to 32 equal arc intervals. The existing longitudinal reducer is reused. It neither inflates radii nor estimates optical opacity, depth or camera-dependent coverage. Cost is bounded by at most 2*N candidate evaluations. Not installed as default or in resident cache; the comparator builds isolated temporary nodes.

Synthetic 512-root cases show increased sampled occupancy of original retained lines (divergent far 781 -> 840 bins; curved far 1060 -> 1106 bins). Actual source 4C at 18,432 fibres, neutral morph, RTX3060 Forward+, native 798x571 MSAA4: matched four views at each of two distances, same material and root backing, same triangle budgets. Display-space error = sum(abs(candidate-full))/sum(abs(full-bare)).

| Distance / view | Previous selector | Coverage-aware |
|---|---:|---:|
| 0.95 m/front | 0.2245 | 0.2275 |
| 0.95 m/left | 0.3077 | 0.3026 |
| 0.95 m/back | 0.2917 | 0.2910 |
| 0.95 m/top | 0.2383 | 0.2420 |
| 2.1 m/front | 0.4522 | 0.4517 |
| 2.1 m/left | 0.5671 | 0.5622 |
| 2.1 m/back | 0.5534 | 0.5531 |
| 2.1 m/top | 0.4653 | 0.4718 |

Mid 755,712 triangles and Far 377,856 triangles for both selectors. GPU p50 equal within reported precision (0.796 and 0.534 ms respectively); selection CPU 2000 -> 3134 ms / 1305 -> 1844 ms. One run, no significance estimate. No useful improvement in rendered coverage at same count; do not adopt. Proxy occupancy is not actual visible coverage. [Matched captures](groom-review/gpu-coverage-selection-ab.jpg).

## Temporal sampling of original GPU ribbons

18,432 original 4C strands, 16 frames at calibrated 0.25 pixel orthographic shift, fixed frontal ROI 326,105,146,52, aligned by one integer pixel across four-frame pairs. Hold images after 1,4,12,24 frames. Shaded perspective orbit timing separate (60 frames, no readback). No change to source token, node or author document.

| Filter | Aligned display luminance MAE (8 bit) | Hold 1 vs 24 | Hold 12 vs 24 | GPU p50 |
|---|---:|---:|---:|---:|
| Native MSAA4 | 0.0829 | 0 | 0 | 1.892 ms |
| Spatial 200% | 0.0291 | 0 | 0 | 3.760 ms |
| TAA + MSAA4 | 1.0748 | 1.4859 | 1.0340 | 2.259 ms |

Spatial is the preferred quality comparator for this fixture, not runtime default. Aligned integer differences are not a complete subpixel flicker test, holds are not calibrated ghosting, and only the camera moves. No dynamic hair validation.

## Opaque shadow pass

`scalp_shadow_proxy.gd` builds a bounded fixed tube subset (no radius inflation, no source changes, SHADOWS_ONLY), sorted-ID midpoint stratification, physical scale 1, zero variation/spread. It is an experiment, not an opacity-equivalent proxy. Synthetic 2048 strands at radius 75 micrometres, 1024 proxy casters, 768x768 receiver-only fixture with independent target/control ROI, density occlusion explicitly off. Actual Forward+ capture: target fraction darkened >0.02 in display luminance 21.994% direct ribbons, 15.132% proxy; mean darkening 0.01806 / 0.01240. Control and off-repeat unchanged exactly. This establishes that real shadows can be cast, not that they reproduce physical hair light transport.

Real groom A/B: 18,432 strands, 40 micrometre nominal radius; proxy 4096 tubes, 16 knots, 368,640 triangles, 196,608 vertices, 1246 ms build. Same source, no density occlusion, two lighting presets, three views per preset. In five of six pairs off-repeat RGB MAE is exactly zero; light 3/front off-repeat MAE 0.0985 (8-bit full-frame) so that pair is inconclusive. In other views direct shadow MAE 0.00003 to 0.04772, proxy 0 to 0.01215: extremely small differences at this viewport/shadow map, not meaningful photorealism. Full-frame MAE dilutes small local effects. GPU medians off/direct/proxy/repeat: light 1 1.816/2.096/1.767/1.659 ms; light 3 1.652/2.071/1.747/1.650 ms. No randomized paired benchmark, no definitive proxy speedup claim. [Captures](groom-review/gpu-ribbon-shadows-ab.jpg).

Studio now has an explicit Forward+ opt-in `Rubans GPU · ombres opaques (exp.)`. Existing key-light shadow switch must also be enabled. Only active ribbon cast flag changes; resident activation reapplies flag, no geometry rebuild. Default off. Actual GPU comparisons used direct cast property before UI wiring; final CPU integration verifies default, enable/disable and all three cached activations. Proxy stays diagnostic-only. Shadows remain opaque, resolution-limited; deep transmittance and moving strand shadow qualification remain open.

## Reproduction and tests

From Godot project, actual GPU scripts use an absolute new OSTRAVON_HUMAN_CAPTURE_DIR:

- `godot --path . --rendering-method forward_plus --script tests/human_groom_coverage_lod_probe.gd -- --profile=9 --lod-cache-comparison`; `python3 tools/human/groom/analyze_lod_coverage.py --selection --input <dir> --sheet <jpg>`.
- `godot --path . --rendering-method forward_plus --script tests/human_groom_ribbon_temporal_probe.gd -- --profile=9 --lod-cache-comparison`; `python3 tools/human/groom/analyze_temporal.py <dir>`.
- `godot --path . --rendering-method forward_plus --script tests/human_groom_ribbon_shadow_probe.gd`.
- `godot --path . --rendering-method forward_plus --script tests/human_groom_ribbon_shadow_studio_probe.gd -- --profile=9 --lod-cache-comparison`; `python3 tools/human/groom/analyze_ribbon_shadows.py --input <dir> --sheet <jpg>`.

CPU coverage 39/39, proxy 13/13, Studio 40/40. GPU temporal 75/75, coverage 49/49, real shadow 35/35; synthetic shadow diagnostic completed with unchanged control/repeat. These are 251 assertions across the final CPU and GPU qualification runs (before UI wiring for real shadow); not a proof of visual quality. Data local in `build/human/groom-backend-audit/{coverage-lod-4c,ribbon-temporal-4c,ribbon-shadow,ribbon-shadow-studio-4c}`. No game runtime/default changes. H2 partial, H3 partial: selection and opaque volume are inadequate for production LOD. Continue H4 guide-driven motion and interpolation without blocking on further thinning heuristics; H3 should use coverage/appearance-preserving strand aggregates or baked cards, then temporal transition tests, not repeated random subset tuning.
