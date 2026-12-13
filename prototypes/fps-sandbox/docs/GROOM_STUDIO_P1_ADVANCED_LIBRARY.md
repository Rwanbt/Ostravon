# P1 — First advanced hairstyle library

## Scope

Eight experimental anatomical recipes, selected in the existing Character Lab / Création tab, in addition to the classic hair presets. They generate actual editable follicle-local GuideSet documents against the current DNA, not a cosmetic selection or pre-baked neutral head. The existing profile schema remains unchanged. The selection and length percentage are authoring inputs; the exact resulting curves persist, not the recipe ID. A saved or customized document is not regenerated on load.

| Stable ID | Texture | Reference length | Guides |
|---|---|---:|---:|
| straight_short_sweep | Straight | 45 mm | 192 |
| straight_side_part | Straight | 90 mm | 192 |
| straight_long_part | Straight | 280 mm | 384 |
| wavy_soft | 2A | 160 mm | 192 |
| wavy_long | 2B | 280 mm | 384 |
| curl_3a | 3A | 120 mm | 384 |
| coil_4a | 4A | 120 mm | 384 |
| coil_4c | 4C | 120 mm | 384 |

The range is 75–125% of reference length. All retain nominal radius 40 µm and current default physics. An explicit Apply action is necessary because generation is a bounded but synchronous authoring operation. Replacing an advanced groom requires confirmation; failure preserves the current draft. Geometry creation uses a temporary hidden model, neutral guide ID selection, actual fitted rest anatomy, anatomical direction field and mesh clearance, validated import into a detached profile. No permanent temporary nodes. Pigment, morphology, eye colors and other material settings are preserved. The usual automatic avatar staging starts after successful generation.

## Evidence

- 24 neutral recipe/length batches, 7,488 guides total; 137 assertions. All preserve first edge, knot count and period contracts; 13–52 knots, max edge error 0.016764 µm, max arc error 0.093226 µm.
- Library builder: 2,955 assertions, all 8 recipes accepted; repeat deterministic, real morphed head and long straight 322 mm test, zero observed free crossings and inward >2 mm over 3,439 reliable contact samples. This is a bounded rest contact proxy, not a global collision guarantee.
- Rendered all eight actual player-style previews on RTX 3060 Forward+, 3,072 sources (rigid GPU ribbons), head width +0.15, brown pigment. [Reference sheet](groom-review/p1-library-game-reference.jpg). In-game thumbnails are crops of those same PNGs, not synthesized target images. First GPU capture run failed to save because the isolated tmpfs user directory could not write (disk quota); captured styles themselves rendered. Rerunning the save and complete UI roundtrip on SSD passed. The initial headless runs after dev sync had stale global class registrations; clean editor import and retest fixed this.
- Main thread authoring times observed ~1.8–12 s, concurrent CPU load. Not a responsiveness guarantee.
- Current 3,072-fibre game preview is visibly too sparse, particularly long styles. **Do not mark P1 visually complete.** The next priority is a properly bounded higher-density creator preview with realistic runtime representation, not adding more recipes or thickening individual fibres indiscriminately. 4C recipe uses existing common rigid avatar mode, not the compact-coil mode15 review. No fade/tied styles yet, no claimed simulation or Windows/mobile validation.

## Follow-up

Retain authoring recipe IDs as stable data keys; persist curves as the authoritative groom. Improve preparation latency and add a density/quality mode without changing gameplay defaults; qualify the actual selected styles on morphed heads, at multiple distances/light conditions and with motion. Only expand to 15–20 styles when the first set is visually useful. P2/P3/P4 still open.

Native captures: build/human/p1-library-1797117200. Tests use isolated data directories; no modification to player saves.
