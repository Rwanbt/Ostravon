# P1 — Crown preservation and irregular frontal implantation

Checkpoint based on ff69d56. This is a retrospective of completed CPU and Forward+ runs, not a new render batch. Both controls are opt-in and default to zero; neither establishes a production hairstyle default.

## What changed

- **Crown preservation** (`part_crown_preserve`, 0–1) attenuates the explicit part field in the upper/posterior scalp while retaining anterior and temporal sweep. The final normalized-Z mask is `smoothstep(lerpf(0.15,-0.20,temple),lerpf(0.60,0.40,temple),z)`, with temple weight from smoothstep(.45,.65,abs(x)). The part strength is blended toward that mask. This preserves the historical field at zero; it is a direction-field change, not a density or collision solver. It affects explicit anatomical generation, not already authored curves.
- **Hairline irregularity** (`hairline_irregularity`, 0–1) modulates neutral surface sampling inside the existing mask, in the frontal 0–10 mm margin. Two signed angular waves (roughly 13 and 6 mm at radius 75 mm), smooth margin/anterior fades and bounded relative amplitude ±45%. It does not move the mask boundary, add authoring IDs or increase nominal width. Probability normalization is undone for the spacing estimate, which is clamped to the unmodulated floor. Fixed count and deterministic prefixes are preserved; changing a sampling setting can reassign preview roots/parents.

## CPU allocation — actual neutral foundation

Bias1, broad volume0, targeted band .5. Edge means frontal azimuth <65° and signed mask margin <10 mm, not a geodesic distance. Crown is y>=1.65 m (overlapping region); posterior azimuth >=115°. Positive/negative counts use signed field >=.2 / <=-.2 respectively; their ratio is a local occupancy diagnostic, not pixel contrast.

| Roots | Edge strength | Edge count | Positive / negative | Ratio | 7–18 mm | Temporal | Posterior | Crown | Spacing floor (mm) |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 18432 | 0 | 950 | 219 / 223 | .9821 | 1531 | 4617 | 8731 | 1840 | .724056 |
| 18432 | .5 | 946 | 219 / 222 | .9865 | 1558 | 4619 | 8753 | 1860 | .724224 |
| 18432 | 1 | 945 | 234 / 197 | 1.1878 | 1545 | 4639 | 8726 | 1824 | .724393 |
| 49152 | 0 | 2495 | 562 / 566 | .9929 | 4088 | 12225 | 23377 | 4961 | .511985 |
| 49152 | .5 | 2484 | 586 / 556 | 1.0540 | 4048 | 12230 | 23453 | 4920 | .512104 |
| 49152 | 1 | 2498 | 601 / 545 | 1.1028 | 4069 | 12190 | 23381 | 4931 | .512223 |

Full strength increases the positive/negative ratio by 20.95% / 11.06% at 18k / 49k. Edge population changes -0.53% / +0.12%, crown -0.87% / -0.60%, posterior -0.06% / +0.02%. The exact 18k prefix of 49k is retained for each setting. Distinct in-mask roots, valid canonical parents, unchanged zero behavior and invalid-input atomic rejection verified. The measured allocation response is modest; neither the ratio nor these counts proves a naturally irregular visual edge.

## Actual Forward+ comparison

RTX 3060, mode11, 18,432 fibres, short straight profile0 (45 mm), long 2B profile2 (280 mm). Previous captures: `build/human/p1-part-band-1797101681`; current captures: `build/human/p1-crown-edge-1797102788`. Same camera/material and fixed scalp masks as the previous review (see [part/band checkpoint](GROOM_STUDIO_P1_PART_BAND.md)). Part position -.30, strength .80, hairline flow .5, sweep .55, lift 10 mm, bias/taper1, broad volume0, targeted band1 for all part/crown/edge rows. Base rows use no part or target band. Edge runs use crown preservation1 and irregularity1; crown rows use irregularity0.

**Version caveat:** short-crown50 is an interim crown attenuation-mask version, not a final-mask 50% rerun. Keep its recorded result for provenance, but do not infer a final-mask short dose-response from it. The final short/long crown100 and edge captures are the primary comparison. The projected measurement masks have identical pixel counts across these rows.

Geometry-majority percentages (pixels in the fixed mask for which the diagnostic geometry signal is majority hair); not physical opacity. Whole and dense bands use different masks.

| Condition | Front dense | Front whole | Left dense | Left whole | Back whole | Top whole |
|---|---:|---:|---:|---:|---:|---:|
| short base (previous) | 25.587 | 43.228 | 15.830 | 56.949 | 62.314 | 51.840 |
| short part+band (previous) | 56.950 | 51.684 | 49.332 | 60.472 | 60.870 | 42.077 |
| short crown50 (interim) | 56.950 | 51.692 | 49.142 | 59.664 | 61.361 | 43.808 |
| short crown100 (final) | 56.950 | 51.684 | 49.714 | 57.804 | 61.765 | 46.347 |
| short edge100 | 56.788 | 51.402 | 50.922 | 58.086 | 61.920 | 46.406 |
| long base (previous) | 17.733 | 38.372 | 13.477 | 83.865 | 99.510 | 87.462 |
| long part+band (previous) | 54.764 | 49.624 | 83.662 | 94.702 | 91.234 | 59.190 |
| long crown50 | 54.737 | 49.607 | 83.217 | 94.609 | 93.382 | 61.674 |
| long crown100 (final) | 54.791 | 49.533 | 83.280 | 93.522 | 97.264 | 65.355 |
| long edge100 | 54.683 | 48.953 | 83.153 | 93.884 | 97.177 | 65.563 |

Final crown100 restores +4.270 / +6.165 percentage points of top whole coverage compared with previous part+band (short/long); back whole +.895 / +6.030 points. Front dense stays effectively unchanged (0 / +.027 points). Side whole drops 2.668 / 1.180 points. The recovery is partial: top whole remains -5.493 / -22.107 points below the no-part baseline. The top upper submask changes 34.767→33.985% short and 42.265→42.433% long, so whole-top improvement does not imply upper-band recovery.

Edge100 compared with final crown100: front dense -0.162 / -0.108 points, top whole +0.059 / +0.208 points. Left edge majority improves 41.922→49.693% short and 51.125→55.010% long; frontal edge majority remains 0% short and falls 1.371→.731% long. Frontal edge green share 4.759→3.946% short and 11.518→10.224% long. The change is not a uniform improvement and must not be interpreted as a complete natural hairline fix.

| Current run | Sources / points | Omitted | Target roots | Spacing floor mm | Cold ms | Ribbon raw bytes |
|---|---:|---:|---:|---:|---:|---:|
| short crown50 (interim) | 18432 / 239616 | 0 | 1564 | .766538 | 7873.340 | 5013504 |
| short crown100 | 18432 / 239616 | 0 | 1564 | .766538 | 9395.804 | 5013504 |
| short edge | 18432 / 239616 | 0 | 1569 | .766921 | 8987.897 | 5013504 |
| long crown50 | 18432 / 663552 | 0 | 1564 | .766538 | 11027.483 | 11796480 |
| long crown100 | 18432 / 663552 | 0 | 1564 | .766538 | 10259.431 | 11796480 |
| long edge | 18432 / 663552 | 0 | 1569 | .766921 | 11024.491 | 11796480 |

All six captures report zero invalid whole-mask pixels (Front 12087, Left 39994, Back 55967, Top 69718). Raw ribbon bytes are not measured VRAM. Cold times are observational, not a speedup claim. All cases retain the intended physical radius and no omitted sources.

### Captures

- [Short: previous part+band / final crown100 / edge100](groom-review/p1-short-crown-edge-ab.jpg)
- [Long: previous part+band / final crown100 / edge100](groom-review/p1-long-crown-edge-ab.jpg)

Each sheet uses existing front, left and back portraits and top diagnostic geometry PNGs from the actual run directories, resized uniformly and labelled; no retouching or synthesized comparison. The interim short-crown50 is deliberately not included in the visual final-mask comparison.

## Verification accounting

Completed logs in `build/human/p1-crown-edge-1797102788`:

| CPU suite | Passed |
|---|---:|
| human_avatar_async_source_test | 27 |
| human_groom_front_redistribution_probe | 7 |
| human_groom_front_volume_test | 176 |
| human_groom_hairline_irregularity_test | 55 |
| human_groom_part_band_studio_test | 30 |
| human_groom_part_crown_test | 10943 |
| human_groom_part_field_test | 8213 |
| human_groom_prepared_source_store_test | 19 |
| human_groom_scalp_source_cache_test | 23 |
| **CPU total** | **19493** |

Six GPU run.log files each report 34 passed, 0 failed = 204 checks (including interim short50). The JSON report records 33 before its final write check; use the terminal run.log totals. Combined 19,697 checks, zero failures; these are assertions/scenario checks, not 19,697 independent test programs. Existing check/import logs contain no matched ERROR/WARNING. No new GPU runs or code changes were made to document this checkpoint.

## Decision / remaining

Keep both controls experimental and opt-in. Crown100 recovers meaningful whole-top/back coverage while preserving most frontal benefits; use it for the next matched visual review rather than declaring the crown problem solved. Edge100 shows a modest local redistribution and side-edge signal improvement, with unchanged or weaker frontal edge. More realistic edge silhouette, baby hairs, long-hair mass/drape, crown fill, morphology/lighting/motion comparisons, contact and final preset qualification remain open. No gameplay default, export, commit or push is implied.
