# H2 — Cross-style master qualification

## Protocol

Neutral anatomy, 192 editable guides, natural anatomical generator, nominal guide arc 120 mm, profiles 1 (straight), 3A (wide curls) and 4C (tight coils), 98,304 independent roots. Same flow, hairline density/taper, micro-clumping and brown pigment as earlier H2 probes; mode 7 coherent, nominal radius 40 µm, root backing and optical occlusion 0.5. Actual RTX 3060 Forward+, 798×571 output, spatial 200% / MSAA4, camera 0.43 m, FOV 43°, discrete front/left/back/top views with camera interpolation disabled and eight manual settling draws. For each pose capture bare anatomical mask, anatomical band labels, actual shaded image, green fibre geometry vs blue skin, and green geometry plus red backing. Neutral fixture only; no extrapolation to other morphologies. All accepted runs require 98,304 sources, no omissions or skips, exact core/tube partition, budget, unchanged document, full backing and valid density volume. Zero cards is acceptable if the full tube population survives.

Majority coverage counts display-encoded pixels with green >100 and >30 over other channels, not a physical opacity. Continuous signal G/(G+B) supplements it. Skin fraction uses the backing diagnostic and excludes geometry-majority pixels; this is not literal exposed-skin area. The dense frontal band is 7–18 mm from the existing anatomical boundary, not a geodesic distance; the naturally sparse edge is excluded from the 90% target. No GPU timing or physical fibre movement tested. Top/back all-scalp masks include different projected anatomical regions, not the same surface area.

## Qualified results

| Profile | Fibres | Core sources | Triangles | Vertices | Resampled tubes |
|---|---:|---:|---:|---:|---:|
| Straight | 98304 | 20761 | 7012662 | 3758928 | 0 |
| 3A | 98304 | 2839 | 8603708 | 4595256 | 0 |

| Region (geometry-majority pixels) | Straight | 3A |
|---|---:|---:|
| Front dense | 94.06% | 94.74% |
| Front whole scalp | 77.88% | 78.09% |
| Left whole scalp | 97.53% | 97.50% |
| Back whole scalp | 100.00% | 99.99% |
| Top whole scalp | 99.99% | 99.93% |

Front dense continuous signal: straight 80.04%, 3A 79.96%. Front whole-scalp skin fraction 12.48 / 12.40%; do not conflate with uncovered geometry. Both accepted master runs passed 36/36 checks, 40 PNG total. Straight and 3A remain below the 4.8M vertex ceiling. 3A uses far fewer cards and about 22.7% more triangles than straight; this is not a GPU cost comparison. The straight baseline reproduces the previous front master result. Visually the mass is more continuous than at 18,432 sources; hairline is regular and ends still rigid. Wide curls look like thick clumped masses rather than convincing individual curls. Coverage success does not validate realism. The initially rejected 4C run and its functional recovery are tracked separately below.

## Reproduce

From the Godot directory, with distinct isolated XDG_DATA_HOME and capture paths:
```sh
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute-dir> godot --path . --rendering-method forward_plus --script res://tests/human_groom_master_style_probe.gd -- --profile=0
# Repeat with --profile=4 and --profile=9, sequentially.
```
Local captures: build/human/groom-master-styles/{p0,p4,p9}/. Review sheet master-review.jpg. Failure records and logs must remain separate from accepted capture manifests.


## Historical rejection of tight-coil master

4C at 120 mm failed the actual GPU run at the mesh completeness gate; no qualified captures or coverage result. The subsequent headless diagnostic reproduced empty backend stats and a null mesh, both in the attempted layered profile and in the full tube reference. The UI can automatically fall back to mode 0 after a failed layered build; record requested/selected mode explicitly before interpreting this as a mode-specific failure. This does not isolate the rejecting stage. It does establish that the full-source rendering path must be diagnosed before qualifying this 4C master. Do not silently drop sources, loosen curve validation, enlarge radius or increase budgets. Smaller 4C fixtures were previously valid; the failing length and density are explicitly part of the regression case. Reproduce with `-- --profile=9 --diagnose` in headless mode, using a distinct output directory. Failure evidence: p9.log and p9-diagnose/master-style-failure.json, p9-diagnose.log. H2 stays partial; outdoor HDR environment and physical motion remain unqualified.


## 4C recovery — functional qualification, optical limitations

The stage replay (`tests/human_groom_master_stage_probe.gd`, headless, same canonical fixture) retained 98,304 expanded and clumped curves. At 16 knots, 45 original curves failed parallel transport after simplification and five additional curves failed after deterministic terminal shortening. Distinct knots were present; near-antiparallel adjacent tangents triggered the existing guard. The minimum observed dot product was -0.99999308586121. The fix retries only rejected, independent, unpinned, already resampled, zero-spread tubes. It searches bounded single-knot exchanges on original source indices, ranked by maximum source-arc chord error, then a same-count uniform source-index fallback. Both original and shortened paths must pass the existing frame validator. Root/tip source positions, point budget, pins and accepted historical paths are not intentionally modified. Three captured source trajectories are regression fixtures; 79/79 assertions and 5361/5361 volumetric assertions passed.

A separate optical failure was reproduced after mesh recovery. Actual full source extent is 0.159789 × 0.167134 × 0.199530 m; the 48³ grid requests 4,835,519 equal-arc midpoint samples, exceeding MAX_SAMPLES=4,000,000. Minimum source edge 1.399 mm, maximum length 120.0013 mm, no nonfinite points. The grid fallback chooses the largest integer resolution in [8, requested] under the exact count bound, using monotonic binary search. Strict bake remains the default API; Studio opts in. Existing admissible requests retain exact resolution and bytes. For 4C, 40³ fits with 3,983,214 samples; half-cell quadrature spacing, all source IDs, tapered projected mass and isotropic bounds are preserved. No budget or radius increase. `frame_recovered_roots` is now propagated to Studio stats; actual master reports 50.

| Metric | Qualified 4C |
|---|---:|
| Sources / backing roots | 98,304 / 98,304 |
| Individual tubes / cards | 98,304 / 0 |
| Triangles / vertices | 8,847,360 / 4,718,592 |
| Vertex ceiling | 4,800,000 |
| Omitted / skipped | 0 / 0 |
| Recovered frames | 50 |
| Front dense majority | 97.11% |
| Front dense continuous signal | 88.73% |
| Front whole scalp majority | 79.13% |
| Left / back / top whole scalp majority | 95.99% / 97.90% / 98.31% |
| Front edge majority | 0.46% |
| Front whole scalp skin diagnostic | 12.12% |
| Grid / cell size | 40³ / 5.825 mm |
| Deposited vs expected projected mass | 0.755660483 / 0.755660500 m² |
| Relative deposited mass error | 2.17e-8 |
| Encoded mass / relative error | 0.464989366 m² / 38.47% |
| Clipped voxels / peak tau | 2340 / 23.1271 |
| CPU bake (single observation) | 9.277 s |

Actual Forward+ RTX 3060, 798×571, spatial 200%, MSAA4: 37/37 checks, 20 PNG. Backing and volume are tested separately, with actual source count, sample limit and deposition mass check. All 16 diagnostic images are SHA-256 identical to the previous recovered-mesh/failed-volume run; four shaded images changed. The 4C coverage objective is satisfied on this neutral fixture only. Inspecting all four shaded views shows a compact cap-like mass, visible clump boundaries/patches at crown and rear, and a very regular frontal contour; not convincing individual coils. The 16-knot master also retains only 72.52% median arc length on the earlier longitudinal sample. H2 is **partial**, not physically calibrated. The historical RH encoding and shader clamp at tau=4 saturate high-density cells: 38.47% of deposited mass is lost in storage. Do not equate `density_valid` with optical fidelity. Next isolate encoding dynamic range, shader transport/saturation and spatial grid convergence with A/B at identical geometry; continue H3 only with explicit fidelity constraints. No new GPU timing or gameplay performance conclusion.

Reproduce `-- --profile=9` using the command above. Stage replay: `OSTRAVON_HUMAN_CAPTURE_DIR=<absolute-dir> godot --headless --path . --script res://tests/human_groom_master_stage_probe.gd`. Accepted local artifacts: `build/human/groom-master-styles/p9-optical/` (20 PNG, manifest, stage JSON, logs, review.jpg). Previous failed run `p9-retry/` retained separately. The API tests use CPU half-encoding comparisons and exact count selection; optical Studio cache/material assertions passed. No changes to user groom document or authored radius.

Final regression suites: frame recovery 79/79, volumetric mesh 5361/5361, optical density 286967/286967, optical Studio 20/20, layered Studio 20/20, fibre LOD 45/45, stage cache 78/78, scalp preview cache 367/367, master GPU 37/37. Headless editor import succeeded. Only Groom Studio files are staged; unrelated animation UID files remain untouched.
