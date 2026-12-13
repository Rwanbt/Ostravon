# H2 — Anatomical frontal bands and length-only recovery

Mode 10 is an experimental derivative of mode 7. It retains the exact sample IDs, parent bindings, root positions, width scales and pins. It uses the original shortening envelope (regional taper and neutral margin weights) to recover at most 10% of the guide length, bounded by the nominal guide length and 5 mm of point displacement. The outermost 2 mm are untouched, with a smooth fade through 4 mm. Pinned parents and accessory/protected labels are excluded. Existing clumped trajectories are scaled about their root, preserving directions and the number of longitudinal samples; no authored guides are changed. This does not prove collision-free geometry or a physical solution for hair drape. The pre-deformation source cache remains intact; optical/backing diagnostics use the final source curves.

The neutral anatomy diagnostic separates visible scalp pixels into 0–3 mm edge, 3–7 mm transition, 7–18 mm dense frontal region, above 18 mm, lateral cutoff, other scalp and unclassified. The bands are based on vertical distance from the existing conservative hairline and frontal azimuth <=65 degrees, not geodesic distance; the lateral cutoff is separated when it dominates the margin within 7 mm. The neutral fixture is required for interpreting these regions. The masks use pure palette colors, explicitly account for ambiguous samples, and are reused for A/B at identical camera settings. Majority-pixel geometry coverage is not physical transmittance.

Synthetic tests: 78/78 assertions, including exact widths, roots, pinned parent/label preservation, bounded displacement, disabled no-op and exhaustive diagnostic partition.

Reproduce GPU comparison:
```sh
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute path> godot --path . --rendering-method forward_plus --script res://tests/human_groom_frontal_length_studio_test.gd -- --capture --front-side
```
For the master CPU test use --headless and -- --master, without --capture.

## Qualified high-density comparison

Godot 4.7.2 import successful. Two test-harness faults (typed-array assignment and snapshots aliasing a cleared cache) were corrected before qualification. Final headless studio 17/17 at 18432 hairs: 2621 recovered trajectories, width/roots exact, restored baseline mesh and attached curves exact. GPU RTX 3060 Forward+, 49152 roots, 798x571 viewport, same coherent shading, occlusion 0.5, camera and material; 31/31 assertions. Mode 10: 7085/7086 candidates recovered, maximum displacement 5.0001 mm (float tolerance), maximum recovery 5.52% of nominal guide length, zero omitted. Triangles 3379676 -> 3380374. No meaningful visual improvement.

| Region/view | Baseline geometry majority | Length recovery geometry majority |
|---|---:|---:|
| Front all | 66.72% | 66.56% |
| Left all | 94.86% | 94.76% |
| Front edge 0–3 mm (1094 pixels) | 0.00% | 0.00% |
| Front transition 3–7 mm (1395 pixels) | 4.87% | 4.16% |
| Front dense 7–18 mm (3705 pixels) | 70.45% | 70.15% |
| Front upper >=18 mm (5244 pixels) | 95.79% | 95.80% |
| Left dense 7–18 mm (1573 pixels) | 55.63% | 54.86% |

Front dense band has 0% blue-majority skin in both modes, but not 100% geometry-majority coverage: the other pixels can be backing-dominant or mixed. This must not be interpreted as measured physical opacity. The 0–3 mm edge is intentionally sparse and must not be required to meet the dense band target. 393 front pixels remain unclassified at band boundaries. The diagnostic confirms the dense band is below the target, but does not establish a causal mechanism. Increasing length alone did not help. Retain mode 10 as optional comparison and preserve all defaults. Next quantify projected root/shaft occupancy and physical radius versus antialiasing and mask placement, rather than adding arbitrary length or width. The conservative mask has not yet been artist-approved; additional morphologies, lighting and temporal stability remain unqualified. Evidence: build/human/groom-frontal-length/front-side-review/frontal-review.json and PNGs.

## Master headless qualification

The actual 98304-source groom passes the focused studio suite 17/17 with mode 7 and mode 10, including deterministic return to mode 7 and a separate tied fixture. Mode 10: 14144/14145 length-recovery candidates, 20822 sources represented by core/intermediate ribbons and 77482 tubes in four batches, 3756000 vertices (4800000 ceiling), 7007172 triangles, zero omitted. Maximum displacement 5.0001 mm within float tolerance. The separate tied fixture uses the small density setting; do not infer master-density pinned/attachment performance. This verifies CPU generation and cache/metadata integrity, not a 98304-source GPU visual or runtime performance result.
