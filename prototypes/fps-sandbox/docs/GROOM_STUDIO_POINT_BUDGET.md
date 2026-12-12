# H3 — Fixed-budget longitudinal allocation experiments

H3 exploration can proceed independently of remaining H2 quality failures. Do not treat a dense master as a runtime asset or a geometry-only metric as equivalent visual quality.

## Protocol

Use the existing neutral anatomical generator at 3,072 independent roots, 192 guides; 3C/4A/4B/4C at 120 mm and 4C at 60 mm nominal arc length. Select 128 deterministic stratified IDs from each source population. For each profile use caps 16/21/32, with the exact total count actually emitted by the legacy knot selector as the budget (sum of min(cap, source points)). Measure pre-emission piecewise linear centerlines with matched-source-arc metrics from H2. Zero variation, no cards, no extra points outside original source knots. Geometry only; no GPU or optical measurement.

Two offline candidates in scalp_point_budget.gd, both bounded to 512 independent roots and 64 source knots:

- Greedy allocation starts with endpoints, first edge and at least four points. Give one point to the root with largest remaining max(matched-arc maximum error, 0.25 × lost length in metres); within each root use the existing split heuristic. Deterministic sorted IDs. Fully protected roots retain all original knots; reject an insufficient or excessive budget.
- Guarded exchanges start from a **separate first-edge-protected uniform selector**. Generate nested choices within ±4 knots around its uniform count. At most 2N transfers, choose a distinct donor and recipient that strictly decrease the summed cost (RMS error squared + squared quarter-length loss). Each final path may exceed its protected-uniform max error by at most 0.2 mm and lose at most one percentage point of length retention. Protected roots must already fit at full source detail, otherwise reject. These numerical tolerances are experimental and not calibrated perceptual limits. The explicit protection map preserves full original source knots, not arbitrary interpolated pin fractions; attached source integration is not implemented. Both preserve the first authored source edge, which the legacy selector does not always retain at low caps. Do not attribute all differences to redistribution; compare exchanges directly to protected uniform.

Neither helper is used in production. Candidate generation/evaluation and global scans are intentionally offline; no runtime claim. The first implementation of the guarded comparator had an untyped Array passed to a typed split routine, which repeatedly failed in a loop; terminated only that test process, fixed typed initialization and added failed-split rejection before rerunning.

## Results

17/17 synthetic assertions, including determinism, exact budget, full protected source, rejection of insufficient budget, per-root loss gates and beneficial transfer on mixed synthetic geometry. Final real subset comparison 62/62 assertions, 15 cases × 128 paired source IDs = 1,920 comparisons across four selectors. The earlier greedy-only run passed 47/47; not counted as independent final evidence.

| Profile / cap | Legacy max P95 mm | Greedy max P95 | Protected uniform | Guarded exchange | Transfers |
|---|---:|---:|---:|---:|---:|
| 3C 120 / 16 | 2.858 | 2.816 | 2.872 | 2.869 | 3 |
| 4A 120 / 21 | 2.284 | 2.249 | 2.297 | 2.296 | 24 |
| 4B 120 / 21 | 2.106 | 2.449 | 3.322 | 3.306 | 9 |
| 4B 120 / 32 | 1.749 | 0.905 | 0.905 | 0.905 | 0 |
| 4C 120 / 16 | 3.404 | 4.009 | 5.988 | 4.012 | 49 |
| 4C 120 / 21 | 2.569 | 2.573 | 2.575 | 2.575 | 0 |
| 4C 120 / 32 | 1.456 | 1.450 | 1.452 | 1.450 | 37 |
| 4C 60 / 21 | 1.266 | 0.692 | 0.692 | 0.692 | 0 |

4C 120 mm cap 16: same 2,048 total points, greedy raises median length retention 72.52 → 74.55% but worsens maximum error P95 (3.404 → 4.009 mm); 109/128 source max errors increase by more than 2 µm. Guarded exchanges improve their protected-uniform median length 65.44 → 70.87%, and reduce max P95 5.988 → 4.012 mm, aggregate experimental cost by 20.61%, but still lose to legacy on both length and max P95. Protected initial edge changes the selection enough to matter, not necessarily for the better. At cap 21 and 32 the guarded benefits are limited. At full source capacity cost is effectively zero; do not report percentage savings from numerical noise. At cap 21 for 4C 60 mm and cap 32 for 4B 120 mm, improved metrics come from first-edge selection alone (zero transfers).

Conclusion: neither method is ready for production, and no global geometry budget or hair radius change is justified. H3 needs quality-aware allocation within the real tube builder, per-profile minimum detail, and a representation that can preserve apparent mass while reducing geometry (e.g. curve/analytic coverage or view-dependent representations), with measured silhouette, screen-space error and GPU time. Do not force incompatible curls into cards or accept lower error in one objective as an overall quality improvement. The master remains a creation reference. No attach/simulation/multi-character performance evidence.

## Reproduce

From Godot project directory, with isolated XDG_DATA_HOME:
```sh
godot --headless --path . --script res://tests/human_groom_point_budget_test.gd
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute-dir> godot --headless --path . --script res://tests/human_groom_point_budget_probe.gd
```
Local manifest: build/human/groom-point-budget/guarded/point-budget-review.json. No generated evidence in Git.
