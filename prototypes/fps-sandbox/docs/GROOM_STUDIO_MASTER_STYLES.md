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

Front dense continuous signal: straight 80.04%, 3A 79.96%. Front whole-scalp skin fraction 12.48 / 12.40%; do not conflate with uncovered geometry. Both accepted master runs passed 36/36 checks, 40 PNG total. Straight and 3A remain below the 4.8M vertex ceiling. 3A uses far fewer cards and about 22.7% more triangles than straight; this is not a GPU cost comparison. The straight baseline reproduces the previous front master result. Visually the mass is more continuous than at 18,432 sources; hairline is regular and ends still rigid. Wide curls look like thick clumped masses rather than convincing individual curls. Coverage success does not validate realism. The 4C run is tracked separately below; do not generalize accepted results to it.

## Reproduce

From the Godot directory, with distinct isolated XDG_DATA_HOME and capture paths:
```sh
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute-dir> godot --path . --rendering-method forward_plus --script res://tests/human_groom_master_style_probe.gd -- --profile=0
# Repeat with --profile=4 and --profile=9, sequentially.
```
Local captures: build/human/groom-master-styles/{p0,p4,p9}/. Review sheet master-review.jpg. Failure records and logs must remain separate from accepted capture manifests.


## Rejected tight-coil master

4C at 120 mm failed the actual GPU run at the mesh completeness gate; no qualified captures or coverage result. The subsequent headless diagnostic reproduced empty backend stats and a null mesh, both in the attempted layered profile and in the full tube reference. The UI can automatically fall back to mode 0 after a failed layered build; record requested/selected mode explicitly before interpreting this as a mode-specific failure. This does not isolate the rejecting stage. It does establish that the full-source rendering path must be diagnosed before qualifying this 4C master. Do not silently drop sources, loosen curve validation, enlarge radius or increase budgets. Smaller 4C fixtures were previously valid; the failing length and density are explicitly part of the regression case. Reproduce with `-- --profile=9 --diagnose` in headless mode, using a distinct output directory. Failure evidence: p9.log and p9-diagnose/master-style-failure.json, p9-diagnose.log. H2 stays partial; outdoor HDR environment and physical motion remain unqualified.
