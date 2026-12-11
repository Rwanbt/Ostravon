# H2 — Adaptive interior core and frontal redistribution

Experimental manual LOD 6, independent of the existing reference and baseline layered mode 5. Original atlas; rejected interior groups partitioned deterministically by root/mid/tip shape, at most depth 2, four sources per child, 1536 cards and joint vertex budget. Existing width/depth/order gates, protected parents, pins, thin fibres, disjoint IDs and half-parent limit remain. Front redistribution (0/50/100%) defaults to zero; source count stays fixed, changing distribution invalidates the sampler and coverage cache. No authored document changes.

## Qualification

Headless checkpoint: generator 62/62 (including 98304 canonical sources), front sampler 176/176, studio 30/30, regressions 365/365. Master generator: 260 to 1138 cards, 13443 to 32465 consumed sources, 430/456 rejected parents recovered. No GPU timing inferred.

Actual RTX 3060 Forward+, 49152 sources, 798x571 viewport, 192 guides, 40 micrometre radius, identical settings except representation and optional redistribution. Reproduce with tests/human_groom_adaptive_studio_test.gd -- --capture --front-only and OSTRAVON_HUMAN_CAPTURE_DIR set to an absolute output directory. 35/35 assertions, cache identity preserved, import successful. Evidence: build/human/groom-adaptive/front-review/layered-review.json and PNGs (local).

| Mode | Triangles | Front geometry majority | Front skin majority |
|---|---:|---:|---:|
| Reference | 4423680 | 66.70% | 13.86% |
| Layered | 4232532 | 66.70% | 13.86% |
| Adaptive | 3345836 | 64.56% | 13.87% |
| Adaptive + front 100% | 3357470 | 63.24% | 13.91% |

Adaptive: 1178 cards, 12264 consumed, 36888 tubes, 567/655 rescued; zero skipped. Front deep roots 10768 to 12606 but anterior samples 12966 to 12102. The coverage regression is real on this fixture: neither option qualifies as a visual improvement. Majority-colour diagnostics are not optical transmittance. Keep both options experimental; preserve baseline default. Full four-angle adaptive comparison, temporal stability, mipmaps, GPU cost, other hairstyles/morphologies unqualified.

Next: improve spatial/directional coverage of intermediate and top layers before optimizing runtime, evaluate projected alpha and hairline preservation at equal source counts. Do not trade away coverage for triangle counts.
