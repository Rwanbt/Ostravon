# H2 — Fixed-mesh subpixel sampling qualification

New standalone actual Forward+ diagnostic, not a new hair mode. The same mode-7 mesh, coherent optical material, pose, source binding, nominal 40 micrometre radius, camera, fixed 798x571 output and anatomical masks are used across six cases. Internal scale and MSAA/TAA are the only intentional case variables. No project settings or authored groom are changed. Internal scale is the requested viewport property; actual internal attachment dimensions were not independently queried. The spatial-200 repeat controls for static reproducibility. TAA is evaluated after 32 process frames, not a temporal-motion qualification; other cases use eight frames.

Alongside the historical green-majority fraction, the diagnostic computes mean G/(G+B) in the display image over valid pixels, a histogram in four ratio bins, and invalid pixel counts. This is a continuous display-space proxy, not linear energy, opacity, physical transmittance or a calibrated coverage estimator. The bare scalp and anatomical bands are captured once with spatial 200% / MSAA 4x and reused for all cases. Width projection uses the actual root width scales and camera plane, not exact rasterized cylinder silhouettes or taper along the shaft. At the same output resolution the physical hair is subpixel.

## 49152-source run

RTX 3060, Forward+, 3379676 triangles. 29/29 runtime assertions; synthetic metric test passes. Initial parser error from the reserved identifier signal was fixed before actual capture. Median root diameter projection 0.12274 output pixels, P10 0.10254, P90 0.15527. Fixed dense-band mask 3705 pixels, zero invalid diagnostic pixels in all cases.

| Configuration | Front majority | Dense band majority | Dense band display green share |
|---|---:|---:|---:|
| Native no AA | 67.79% | 70.66% | 70.66% |
| Native MSAA 4x | 62.60% | 62.54% | 69.83% |
| Spatial 150% MSAA 4x | 66.30% | 68.96% | 64.82% |
| Spatial 200% MSAA 4x | 66.72% | 70.45% | 64.03% |
| Native TAA + MSAA 4x | 68.12% | 74.66% | 65.37% |
| Spatial 200% repeat | 66.72% | 70.45% | 64.03% |

Spatial-200 repeat color and diagnostic PNGs identical SHA-256. Majority and continuous metrics diverge, especially in the natural transition band: at spatial 200%, 4.87% majority vs 35.22% mean display green share. Thus a fixed majority threshold is not an adequate physical coverage target. No case achieves 90% dense-band majority at 49152 sources. The static TAA result is not grounds for making TAA the default; motion, flicker, ghosting and cost remain untested. No runtime FPS inference.

Reproduce:
```sh
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute path> godot --path . --rendering-method forward_plus --script res://tests/human_groom_sampling_probe.gd
```
Add `-- --master` for 98304 sources. Local captures and JSON manifests under build/human/groom-sampling/.

## 98304-source actual GPU qualification

RTX 3060 Forward+, same fixed viewport, camera and 3705-pixel dense-band mask. Mode 7 generated all 98304 fibres, 7012662 triangles and 3758928 vertices within the 4800000 ceiling, zero omissions. All 29 assertions passed. Median nominal projected root diameter 0.12271 px, P10 0.10263, P90 0.15527.

| Configuration | Front majority | Dense band majority | Dense band display green share |
|---|---:|---:|---:|
| Native no AA | 78.46% | 88.18% | 88.18% |
| Native MSAA 4x | 75.92% | 87.80% | 85.95% |
| Spatial 150% MSAA 4x | 77.87% | 92.52% | 80.69% |
| Spatial 200% MSAA 4x | 77.88% | 94.06% | 80.04% |
| Native TAA + MSAA 4x | 78.49% | 95.84% | 82.21% |
| Spatial 200% repeat | 77.88% | 94.06% | 80.04% |

Repeat spatial-200 color and geometry PNGs have identical SHA-256. At fixed spatial-200 filtering, doubling source density improves dense-band majority from 70.45% to 94.06% (+23.62 percentage points before rounding), and continuous green share from 64.03% to 80.04%. Visual inspection shows a denser frontal band and still-visible fine root transition; no photorealism claim. The 90% static majority target is exceeded at master density with spatial 150/200 and TAA, but this is not 90% physical opacity. Keep spatial 200 as the existing comparison protocol, do not change defaults or choose TAA from static results. Next: temporal stability, moving camera, actual frame cost and calibrated coverage diagnostics before H3 runtime optimization. Other views, morphologies and authored styles remain to qualify.
