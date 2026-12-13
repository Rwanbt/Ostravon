# H2 — Wide camera orbit and screen-space visibility changes

## Protocol

Fixed coherent mode 7, advanced optics, unchanged source document, no omitted fibres, vertex budget checked. Neutral anatomical natural groom, nominal radius 40 µm, brown hair, occlusion 0.5; same geometry and lighting as the previous master probes. Actual RTX 3060 Forward+, 798×571 output, 0.43 m perspective camera distance, 43° FOV, pitch zero. Four filters (native MSAA4, spatial 150/200% with MSAA4, native TAA+MSAA4). A half-turn from 0 to 180 degrees advances by 5 degrees every three explicitly drawn frames (nominal draw delta 1/60 s; not wall-time gameplay). Seven key poses at 30-degree intervals, followed by holds of 1/4/12/32 cumulative rendered frames. Each filter has a separate stationary reference at each exact pose, eight settling draws for spatial-only and 96 for TAA. A 32-draw repeat at 180 degrees measures residual static variation. Start history is warmed at 0 degrees; no claim of engine history reset or fully converged TAA.

Separate shaded and diagnostic passes follow the same scripted pose sequence. Diagnostic labels: black background, blue bare body (no root backing), green tubes and existing coherent core debug emission with atlas/hash coverage retained. Body-only spatial 200 captures establish the projected bare body footprint at each pose. In displayed RGB, hair/body classification uses strict green/blue dominance and a channel threshold of 32/255; background has all channels below 32. Ambiguous pixels are not assigned to a class. A few separately rendered facial elements are not explicitly labelled. The silhouette is green-classified pixels within the bare-body-only background mask, not a physical opacity or full hair coverage metric. IoU is intersection/union of those projected silhouette masks; missing/extra are relative to the reference. Newly hair/body/background masks are label transitions between consecutive 30-degree **static** poses; these are screen-space visibility-change proxies, not motion-vector tracked surface disocclusions. RGB MAE is the mean of absolute differences in the three displayed channels (0–255). Motion is compared only with the same-angle static image, never directly with a different pose. Same-filter masks and shared spatial-200 masks are both exported for the temporal error; the shaded pass is independent of the diagnostic pass.

## Capture synchronization

Initial automatic-draw runs failed the non-temporal identity control even at three draws per pose; forcing server synchronization alone was insufficient. Manual drawing with the interpolated camera also failed. Project physics interpolation is enabled, so the rendered transform need not equal the submitted discrete transform between physics ticks. Disabling interpolation on the probe camera only (with transform flush and manual force_draw/force_sync) fixed this on the 18,432-source fixture: all 42 non-temporal moving/static pairs were pixel-identical (3 filters × 7 angles × 2 passes). The analyzer fails closed if any non-temporal pair is not pixel-identical or the manifest does not declare the controlled camera/draw protocol. Rejected pilot captures are not used to infer TAA error. Automatic drawing is disabled only during capture in the standalone process and restored before exit. No gameplay or production defaults changed. No timing is inferred from this image-readback protocol.

## Reproduce

From the Godot directory:
```sh
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute-dir> godot --path . --rendering-method forward_plus --script res://tests/human_groom_silhouette_probe.gd
# Add -- --small (18432) or -- --half (49152) for smaller fixtures.
python3 tools/human/groom/analyze_silhouette.py <absolute-dir> > <absolute-dir>/silhouette-analysis.json
python3 tools/human/groom/test_analyze_silhouette.py
```

Local evidence: build/human/groom-silhouette/{small-discrete,master-discrete}/. Prior pilot directories master, master-aligned, small-sync and small-manual are rejected for motion metrics. Each qualified run saves 159 PNG captures plus a manifest, analysis JSON and log. Keep spatial 200 as qualitative comparator, not a ground truth or runtime default.

## Qualified results

Both density runs passed 172/172 runtime assertions each; 84/84 non-temporal moving/static image pairs were pixel-identical and five Python unit tests passed. 318 PNGs in total, excluding rejected pilots. Small: 18,432 fibres, 1,345,866 triangles, 725,928 vertices. Master: 98,304 fibres, 7,012,662 triangles, 3,758,928 vertices. Zero omissions. Same geometry/document throughout.

| Filter | Small static IoU min vs spatial 200 | Master static IoU min vs spatial 200 | Small moving IoU min vs same-filter static | Master moving IoU min vs same-filter static |
|---|---:|---:|---:|---:|
| Native MSAA4 | 77.70% | 87.97% | 100% | 100% |
| Spatial 150 | 87.20% | 92.96% | 100% | 100% |
| Spatial 200 | 100% | 100% | 100% | 100% |
| TAA + MSAA4 | 88.61% | 93.85% | 92.12% | 95.71% |

Static minimum over seven poses, moving minimum over six nonzero angles. Exact spatial controls confirm matched poses, not general absence of flicker between poses. TAA worst at 150° for both densities; master 722 missing/678 extra projected silhouette pixels, small 1095/1101. On the common spatial-200 visibility-change masks, master TAA max shaded RGB MAE across six angles: newly hair 3.445, newly body 5.359, newly background 0.749 (0–255). Max labelled MAE: 6.106, 10.688, 6.365. Same-filter TAA static repeat at 180° has IoU 99.997% master, 99.985% small. The hold sequence is not monotonic:

| Hold draws | Small TAA IoU | Master TAA IoU |
|---|---:|---:|
| 1 | 95.56% | 97.33% |
| 4 | 94.12% | 96.62% |
| 12 | 93.83% | 96.60% |
| 32 | 97.68% | 98.74% |

Residual history/phase effects are still measurable at 32 draws, despite the stationary repeat being nearly identical. These are not physical disocclusion or ghosting truth metrics. Visual inspection of master at front, oblique, profile, back and TAA at 150° shows coherent overall mass but visibly rigid/planar locks, regular hairline and thin/noisy tips around the nape/temples. Difference image at 150° highlights outline and nape more than central mass. No photorealism claim; no default change. Only one groom, neutral body, one half-turn axis and one controlled speed; no moving strands, other light/color, arbitrary camera path or gameplay validation. Next: multiple authored profiles and all four morphologies, protected tied fixture, then H3 quality-equivalent optimization.
