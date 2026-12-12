# H2 — Style and morphology compatibility

## Purpose and protocol

This is a fixed-source compatibility test, not a proof of collision-free or photorealistic hair. Use the existing anatomical natural groom generator and its clearance stage, 192 editable guides, hairline flow 50%, the existing independent follicle sampler, continuous flow, regional hairline taper/density, micro-clumping and mode 7. Do not edit authored documents, production renderer or defaults.

The CPU matrix generates all ten existing texture profiles at a common 0.12 m nominal guide arc length, plus straight hair at 0.04 and 0.24 m, on the neutral anatomy. For each of these 12 recipes, render 3,072 independent sources in mode 7 and refit the same authored document to neutral, short/wide head, tall/short head, narrow head / gender -0.7, then neutral again. The final neutral refit checks pointwise return within 2 µm, not a visual metric. Per-case checks: actual visible mesh, no omitted/skipped roots, source count, core/tube accounting, at most half the sources represented by cards, 1,536-card and vertex ceilings, actual indexed mesh counts, finite full-source centerlines and widths, root position vs evaluated anatomical barycentric sample (2 µm), exact neutral bindings, calibre metadata and unchanged document. A rejected generation is reported as a failure, even if atomic. A valid zero-card result is a conservative fallback to individual tubes, not a failed build or proof of optimization. Independent samples are not independent authored guides.

The GPU selection is deliberately smaller: short straight hair (40 mm / wide head), long straight (240 mm / tall short head), wide curls (120 mm / neutral), frizzy 4A (80 mm / narrow head), tight 4C (60 mm / neutral), at 18,432 sources; the separate nine-guide ponytail fixture uses 3,072. Use actual Forward+, 798×571 output, spatial 200% / MSAA4, coherent mode 7, advanced optics, brown pigmentation, root backing and occlusion 0.5. Save front, left and back at fixed pose; camera interpolation off in this probe only. Frame each fixture conservatively using source extents, minimum 0.43 m. Mode 0 (full tube reference) and mode 7 share the same source curves, widths, barycentric bindings, camera and authored document; compare within each fixture, not pixel areas across zooms/morphologies. Verify backing and optical volume in the mode 7 capture. No neutral anatomical coverage masks are applied to morphed bodies.

Separate attachment fixture: existing ponytail authored via the tie panel, reference mode versus mode 7, compare attached population and pinned samples; attached sources must remain tubes and pin offset zero. This is not a full matrix of attachment shapes or high-density simulation.

## Reproduce

From the Godot directory:
```sh
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute-dir> godot --headless --path . --script res://tests/human_groom_variants_probe.gd
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute-dir> godot --path . --rendering-method forward_plus --script res://tests/human_groom_variants_probe.gd -- --capture
```

Use separate isolated XDG_DATA_HOME directories; each run writes variants-review.json with case statistics and assertions. Capture data stays in build/human/groom-variants/{cpu,gpu}/, not in Git. Standalone qualification, not a headless CI requirement for the GPU pass.

## CPU results

526/526 assertions; 61 recorded rows (48 distinct profile/length × morph cases, 12 neutral roundtrips and one tied fixture). All 60 untied rows contain exactly 3,072 sources, no omissions or skipped roots; all finite roots match the evaluated sample exactly at stored precision, all bindings and width metadata preserved, neutral-return maximum measured point displacement 0 m. Max observed vertices 294,912 and triangles 571,392. The tied fixture retains 71 attached sources / 71 pinned samples and zero pin offset; 16 unrelated sources represented by interior cards.

| Profile (120 mm) | Core sources range over four morphologies | Resampled tube sources |
|---|---:|---:|
| 1 | 29–37 | 0 |
| 2A | 28–40 | 0 |
| 2B | 28–41 | 0 |
| 2C | 8–40 | 0 |
| 3A | 0 | 0 |
| 3B | 0 | 0 |
| 3C | 0 | 0 |
| 4A | 0 | 0 |
| 4B | 0 | 3072 |
| 4C | 0 | 3072 |

Short straight (40 mm): 62–92 core sources. Long straight (240 mm): 12–20. Curved profiles use conservative tube fallback at this density. The 4B/4C long arc profiles hit the existing longitudinal rendering sample cap and all tubes are resampled; the full source centerlines remain intact but geometry fidelity of tight curls is not certified. This is a material constraint for H3, not permission to loosen the projection/protection gates.

## GPU results and implications

143/143 assertions, 36 PNGs (6 fixtures × 2 representations × 3 views), all source identities, widths, bindings and documents equal in each A/B. No omissions, no shader or import errors. The longer and tied fixtures use a wider framing to fit all trajectories (0.858 and 1.092 m); others retain 0.43 m. GPU cases include all four morphologies collectively, not every possible combination. The CPU matrix was run before capture-only A/B/framing refinements; the CPU assertions were unchanged.

| Fixture | Sources | Mode 7 core sources | Reference triangles | Mode 7 triangles | Change |
|---|---:|---:|---:|---:|---:|
| Straight 40 mm, wide head | 18432 | 5271 | 1327104 | 966556 | -27.17% |
| Straight 240 mm, tall/short head | 18432 | 2198 | 2211840 | 2249708 | +1.71% |
| 3A 120 mm, neutral | 18432 | 65 | 1658880 | 1653360 | -0.33% |
| 4A 80 mm, narrow head | 18432 | 0 | 1990656 | 1990656 | 0% |
| 4C 60 mm, neutral | 18432 | 0 | 2211840 | 2211840 | 0% |
| Tied fixture, neutral | 3072 | 0 | 391332 | 391332 | 0% |

Long straight mode 7 reallocates the remaining vertex budget to 24 samples per tube instead of the reference 21; 16,234 remaining tubes vs 18,432 reference resampled tubes. 1,179,120 vertices within 1.2M ceiling (reference 1,161,216). More triangles here are not a budget violation, nor evidence of worse GPU time. Do not equate core conversion percentage to performance savings. Tight 4C has all 18,432 tubes resampled to 21 points under the shared budget; mode 7 adds no benefit. 4A/4C zero-card A/B images are pixel-identical at all three angles. GPU tied fixture 71 attached/pinned, zero offset, all tubes; the CPU tied fixture has a different preceding generator state, so compare only within each run. Its sparse ponytail is a technical fixture rather than a realistic hairstyle.

Visual review: straight short and long cases preserve gross shape but have see-through scalp, straight hairline and thin ends; curly profiles differ in mass but show patchy scalp, especially around sides/crown, and lack convincing individual curl structure. The tied fixture is visibly very sparse and extended; its preserved pins do not validate the appearance. No general coverage threshold or photorealism certification across morphologies. Full-frame image error would be diluted by face and background, so no quality threshold is assigned to it. No GPU timings taken during captures. H2 remains partial: master cross-style coverage, other colors/light and physical movement not qualified. H3 should consider profile-aware geometric simplification with explicit longitudinal shape/silhouette error, preserve roots and protected strands, and compare at matched quality and measured GPU budgets instead of forcing cards across dissimilar trajectories.

Local review sheets: gpu/straight-review.jpg and gpu/curly-review.jpg.
