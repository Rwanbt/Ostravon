# H2 — Paired visible/hidden hair geometry render cost

Actual RTX 3060 Forward+, Godot 4.7.2, fixed 798x571 output, coherent mode 7, advanced optics, same authored groom and skin root backing in both conditions. Only the fibre MeshInstance3D visibility changes: the underlying root backing and body remain rendered. This estimates marginal viewport GPU cost of rendered tubes and ribbons, including their interaction with the rest of the scene; it is not an isolated shader timestamp or full removal of all hair-related processing. No generation, physics or networking timings.

Four filters, four repeats per filter, 60 frames per condition, order AB/BA/AB/BA. Identical perspective orbit +/-25 degrees at deterministic frame-index angles, warmup 16 frames (32 TAA) per condition. No image readback during measurement, uncapped and vsync disabled in the standalone process. Viewport GPU/CPU timestamps and wall intervals plus visible draw/primitive counters are saved raw. Timestamp latency can decouple exact pose and recorded timing; compare distributions, not framewise differences. Paired delta is median-visible minus median-hidden within each repeat; reported central estimate is median of the four paired deltas. Pooled p50/p95 are nearest-rank statistics; range of paired deltas is descriptive, not a confidence interval. Internal scale is requested viewport setting. No project defaults changed.

Master: 98304 sources, 7012662 triangles, 3758928 vertices, no omissions, 84/84 assertions. 240 GPU samples per condition and filter, 1920 total. Visible primitives median 7049138 vs 36476 hidden; difference exactly 7012662. All conditions preserved same mesh and authored document.

| Filter | Visible p50 ms | Hidden p50 ms | Visible p95 ms | Paired marginal median ms | Paired range ms |
|---|---:|---:|---:|---:|---:|
| Native MSAA4 | 4.764 | 0.350 | 5.304 | 4.416 | 4.390–4.447 |
| Spatial 150 | 5.754 | 0.638 | 6.143 | 5.103 | 5.068–5.178 |
| Spatial 200 | 7.267 | 1.248 | 7.698 | 6.022 | 5.999–6.033 |
| Native TAA+MSAA4 | 5.225 | 0.478 | 5.620 | 4.742 | 4.704–4.770 |

Reproduction: OSTRAVON_HUMAN_CAPTURE_DIR=<absolute path> godot --path . --rendering-method forward_plus --script res://tests/human_groom_cost_probe.gd (add -- --half for 49152 sources). Analyze with python3 tools/human/groom/analyze_cost.py <capture directory>/cost-review.json. Unit checks: python3 tools/human/groom/test_analyze_cost.py. Local raw manifests and summaries under build/human/groom-cost/{master,half}/.

## Half-density comparison

49152 sources, 3379676 triangles, 1819704 vertices, zero omissions, 84/84 assertions. Same protocol, separate process. Visible primitive median 3416152 vs 36476 hidden; exact geometry difference. Another 1920 GPU samples.

| Filter | Visible p50 ms | Hidden p50 ms | Visible p95 ms | Paired marginal median ms | Paired range ms | Reduction vs master |
|---|---:|---:|---:|---:|---:|---:|
| Native MSAA4 | 2.733 | 0.350 | 3.105 | 2.371 | 2.359–2.559 | 46.31% |
| Spatial 150 | 3.749 | 0.639 | 4.024 | 3.111 | 3.071–3.129 | 39.03% |
| Spatial 200 | 5.084 | 1.246 | 5.326 | 3.842 | 3.823–3.998 | 36.20% |
| Native TAA+MSAA4 | 3.069 | 0.478 | 3.299 | 2.590 | 2.580–2.602 | 45.38% |

Import succeeded; four analyzer unit tests passed. 3840 GPU samples and 168 runtime assertions across the two density runs. In spatial 200, half density reduces marginal cost 36.20% but drops prior static dense-band majority from 94.06% to 70.45%; reducing density is not an adequate quality-equivalent optimization. Master marginal cost alone is about 26.5% (native) to 36.1% (spatial 200) of a 16.67 ms 60 Hz frame budget at this fixture's resolution, not a gameplay FPS forecast. Do not extrapolate linearly to 1080p or multiple characters. Neither fixed viewport timing nor the static reference validates a production LOD. Retain mode 7 and spatial 200 comparison protocol for authoring. Next H2: wider-angle silhouette/disocclusion capture and varied morphologies/styles; then H3: distance-dependent representations at equal measured quality with actual runtime budgets and full scene controls. No production default changes.
