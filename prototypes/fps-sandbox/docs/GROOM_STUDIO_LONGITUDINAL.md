# H2 — Longitudinal fidelity of tube centerlines

## Scope and reproducibility

This is geometry qualification, not an optical, collision or photorealism score. No renderer defaults, source documents or production shaders changed.

Generate the same neutral anatomical groom pipeline as the H2 variant qualification (192 guides, hairline flow 50, independent sources, flow and micro-clumping), at 3072 sources. All ten profiles at 120 mm nominal guide arc, plus 4C at 60 mm and straight at 240 mm. Take 128 deterministic equally spaced IDs per recipe from the sorted population (not a random confidence sample). Rebuild independent three-sided tubes using the actual Volume.build implementation at caps 16, 21, 32, 64. Use spread zero, variation zero to isolate longitudinal selection. Repeat cap 21 at variation 0.5 for both 4C lengths and long straight. The latter is the studio's terminal shortening setting, not a resampling correction. These caps reproduce selected budget conditions, but the subset is not a full-density mesh or an exact master population. 64 is a diagnostic full-knot reference, not a proposed master cap.

Decode actual mesh vertices as triplets of section centers in sorted source-ID order, reading UV.x (source arc fraction) for correspondence. Require all IDs, strictly increasing UVs, root/endpoints, finite nondegenerate paths and complete vertex consumption; test unshortened tip and root positions within 2 µm. Radius metadata remains unchanged; no cards or upper-six-face tubes in this probe.

For source and reconstructed piecewise-linear centerlines, use the same normalized source arc parameter. On the union of source and rendered knots, compute the maximum pointwise correspondence error (the maximum on each linear interval is at an endpoint) and exact integrated squared error of the linear difference, square root for RMS. Also measure rendered/source polyline length, summed turning angle and AABB extent difference/norm retention. Sum of unsigned vertex turning angles is discretization-dependent, not a physical bend-radius measurement; extent is not hair volume. No surface Hausdorff or screen-space error is claimed. P95 is nearest rank across the deterministic subset; no inference to other grooms. Full curve samples are not a physical ground truth either.

From Godot project directory, with separate XDG_DATA_HOME and absolute output directories:
```sh
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute-dir> godot --headless --path . --script res://tests/human_groom_longitudinal_probe.gd
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute-dir> godot --headless --path . --script res://tests/human_groom_longitudinal_probe.gd -- --candidate
godot --headless --path . --script res://tests/human_groom_longitudinal_metrics_test.gd
godot --headless --path . --script res://tests/human_groom_longitudinal_optimizer_test.gd
```

Local data: build/human/groom-longitudinal/{cpu,candidate}/longitudinal-review.json.

## Actual emitted tube results

191/191 runtime checks, 51 subset builds, 6528 measured centerlines (repeated caps/variation, not distinct hairs). 10 synthetic metric checks. All source counts and exact ring decoding passed. With variation zero:

| Profile/nominal length | P95 maximum at 16 (mm) | P95 maximum at 21 (mm) | P95 maximum at 32 (mm) | Median length retained at 16 / 21 / 32 |
|---|---:|---:|---:|---:|
| 1 through 3A, 120 mm | <0.001 | <0.001 | <0.001 | 100 / 100 / 100% |
| 3B, 120 mm | 2.223 | <0.001 | <0.001 | 99.84 / 100 / 100% |
| 3C, 120 mm | 2.858 | 1.800 | <0.001 | 94.67 / 99.86 / 100% |
| 4A, 120 mm | 3.977 | 2.284 | <0.001 | 90.04 / 95.44 / 100% |
| 4B, 120 mm | 3.359 | 2.106 | 1.749 | 81.13 / 90.97 / 99.85% |
| 4C, 120 mm | 3.404 | 2.569 | 1.456 | 72.52 / 81.20 / 94.38% |
| 4C, 60 mm | 1.420 | 1.266 | <0.001 | 94.06 / 99.77 / 100% |
| 1, 240 mm | 1.245 | 0.636 | <0.001 | 99.87 / 99.96 / 100% |

At 64 points, all recipes retained all original knots and the measured differences round to zero at 1 µm precision. 4C 120 mm, caps 16/21/32: RMS P95 1.747/1.372/0.575 mm, median turn retention 91.83/93.57/98.40%, extent error P95 2.095/1.443/0.611 mm. Near-retained total turning does not imply retained length or coil geometry. At cap 21 and variation 0.5, 4C 120 mm length median 80.84% vs 81.20% without shortening; long straight P95 maximum 2.966 mm vs 0.636 mm, largely tip shortening. Separate these effects in later quality budgets.

## Offline selector comparator

The legacy Volume._fractions prioritizes the largest arc-matched chord deviation plus a small arc-spacing term. Compare it to a bounded (<=64 source knots) dynamic program choosing exactly the same number of original knots to minimize the maximum matched-arc error. Edge cost is maximum squared deviation of intermediate source knots to a chord at their original arc fractions; recurrence is minimax, with deterministic tie order. Test unconstrained endpoints and a variant requiring the first source edge (exact initial tangent). No new points, root/tip movements or extra knots. This is a diagnostic of the best possible error among knot subsequences under the chosen objective, not a general geometric optimum over arbitrary continuous curves. No attachment handling or renderer integration is claimed. Complexity O(N^3 + K*N^2), bounded memory O(N^2 + K*N); not suitable for direct use on every master fibre without a separately qualified faster implementation. 11 synthetic optimizer assertions including exhaustive enumeration and deterministic return. Candidate probe uses 32 stratified source IDs per recipe at three caps, five recipes, and compares pre-emission paths (variation zero).

### Comparator results

32/32 runtime assertions, 480 fixed-budget source comparisons (three selectors for each). P95 maximum matched-arc error in mm; median retained length in parentheses. These are paired on the 32-ID subset, not the 128-ID emitted-mesh subset above.

| Profile / cap | Legacy | Exact minimax | First-edge protected minimax |
|---|---:|---:|---:|
| 4A 120 mm / 16 | 3.684 (90.18%) | 2.323 (90.19%) | 2.348 (90.55%) |
| 4B 120 mm / 16 | 3.355 (81.37%) | 3.121 (86.16%) | 3.319 (83.67%) |
| 4B 120 mm / 32 | 1.762 (99.84%) | 0.864 (99.89%) | 0.864 (99.89%) |
| 4C 120 mm / 16 | 4.193 (72.99%) | 2.576 (73.87%) | 2.588 (72.09%) |
| 4C 120 mm / 21 | 2.571 (81.78%) | 2.225 (86.98%) | 2.550 (86.11%) |
| 4C 120 mm / 32 | 1.459 (94.35%) | 1.440 (94.43%) | 1.440 (94.47%) |
| 4C 60 mm / 21 | 1.257 (99.79%) | 0.645 (99.84%) | 0.645 (99.84%) |
| Straight 240 mm / 16 | 1.517 (99.88%) | 0.924 (99.91%) | 0.924 (99.91%) |

Unconstrained minimax never exceeds legacy maximum error outside float tolerance by construction and test. Protecting the initial edge can trade off error elsewhere. Neither objective guarantees preserved length: e.g. protected 4C/16 reduces P95 max error by 38.3%, yet median retained length falls from 72.99% to 72.09%. At cap 21 its RMS P95 improves 1.362 -> 0.976 mm while length improves 81.78 -> 86.11%, still a substantial deficit. Do not equate geometric error minimization with optical fidelity. The exact comparator has no production integration or GPU timing. Keep existing renderer and budgets unchanged; H3 needs profile-aware longitudinal allocation, length/shape and silhouette constraints, bounded runtime, attachment protection, and actual GPU A/B. Before declaring H2 complete, qualify pigmentation/lighting and representative multi-style master coverage separately.
