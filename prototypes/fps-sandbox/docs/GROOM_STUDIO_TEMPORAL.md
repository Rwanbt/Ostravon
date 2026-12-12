# H2 — Temporal qualification, master mode 7

Actual Godot Forward+ RTX 3060, 98304 sources, 7012662 triangles, 3758928 vertices, zero omissions. Same mesh and authored document in all four cases, output 798x571. 96/96 assertions, import successful. No production settings changed.

The image pass uses a fixed orthographic camera with 16 samples separated by -0.25 output pixel, then holds the final pose for 1, 4, 12 and 24 cumulative frames. Shaded display-space weighted RGB (0.2126 R + 0.7152 G + 0.0722 B) is compared in ROI x=326,y=105,w=146,h=52. Four-frame-separated pairs are aligned by exactly one integer pixel; mean absolute difference over 12 pairs measures repeatability under integer translation, not general subpixel flicker. Hold MAE is relative to the 24-frame image, not a fully converged reference or direct ghosting measure. Image readback and PNG encoding are excluded from the separate perspective timing pass.

| Filter | Aligned MAE (0–255) | Hold 1 | Hold 4 | Hold 12 | GPU p50 ms | GPU p95 ms |
|---|---:|---:|---:|---:|---:|---:|
| Native MSAA4 | 0.064 | 0 | 0 | 0 | 4.738 | 5.152 |
| Spatial 150 | 3.889 | 0 | 0 | 0 | 5.568 | 5.798 |
| Spatial 200 | 0.041 | 0 | 0 | 0 | 7.120 | 7.362 |
| Native TAA+MSAA4 | 0.647 | 0.986 | 0.840 | 0.597 | 5.135 | 5.350 |

Timing: 24 process/draw samples during perspective orbit +/-12 degrees, warmup 8 frames (24 TAA), vsync disabled and uncapped in probe only. Godot viewport timestamps include whole preview rendering, may be delayed relative to submitted pose; not isolated hair cost, gameplay FPS, or robust multi-run benchmark. Spatial 200 costs about 50% more median GPU time than native MSAA4 in this run. Spatial 150 noninteger sampling phase is a plausible explanation for aligned error, not proven causality. Native and spatial 200 integer-translation repeatability does not prove absence of quarter-pixel flicker. TAA history dependence persists at 12 frames. No motion of hair, silhouette disocclusion benchmark, other grooms or morphologies yet. Keep defaults unchanged.

Reproduce: OSTRAVON_HUMAN_CAPTURE_DIR=<absolute path> godot --path . --rendering-method forward_plus --script res://tests/human_groom_temporal_probe.gd ; optional -- --half. Analyze with python3 tools/human/groom/analyze_temporal.py <capture directory> (Pillow). Local evidence build/human/groom-temporal/master-review/ (PNG, raw timing JSON and analysis JSON). Next: motion-compensated subpixel reference, silhouette/disocclusion, several repeated runs, hair-off control and other densities/styles.
