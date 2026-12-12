# H2 — Regional coverage diagnostics and conservative drape relaxation

Mode 9 is an optional mode-7 derivative, not a new default. Only existing pre-clump curves can replace their micro-clumped variants. Build a head-local frontal orthographic projected-length proxy, with 3 mm cells (maximum 256x256), front-depth gate at 45% of root depth range and root-bounds rectangle with 3 mm margin. Segment contributions are weighted by width scale and projected length, deposited bilinearly with at most eight samples per segment. Greedy deterministic ID order; accept a replacement only if it reduces the squared occupancy sum, preserves local projected mass within 0.5%, preserves the exact first two points, per-edge lengths within 2 micrometres, direction dot >=0.90 and displacement <=3.002 mm. Pinned parents, protected labels and thin strands remain unchanged. No new root, authored curve, strand radius or additional geometry primitive. This proxy does not solve visibility, collisions, actual optical transmittance or lighting, and the frontal objective can trade off against other views. Clump stage cache retains pre-drape curves; optical and root backing diagnostics use final source trajectories.

The diagnostic additionally partitions the bare scalp mask bounding rectangle into 16 image regions with mutually exclusive pixel counts. It reports per-region geometry, backing, skin and mixed majority counts, and minimum coverage among regions with at least 100 mask pixels. This is a fixed-view proxy, not anatomical segmentation or physical coverage. Use the same mask/camera across modes.

## Tests

Synthetic tests: 107 assertions, 6/8 eligible curves relaxed, occupancy energy 0.00945387 -> 0.00895072, fixed mass and exact source metadata. Regional test accounts for all 1600 mask pixels. Godot 4.7.2 import successful. Headless studio: 52/52, 18432 hairs, 2919/16557 eligible curves relaxed, occupancy 232.563626 -> 230.689257 (-0.806%), mass 357.404874 -> 357.388454, max displacement 0.759 mm; 1345530 triangles, zero omitted, exact pre-drape cache retained and authored document unchanged.

Reproduce: OSTRAVON_HUMAN_CAPTURE_DIR=<absolute path> godot --path . --rendering-method forward_plus --script res://tests/human_groom_drape_studio_test.gd -- --capture --front-side. Evidence: build/human/groom-drape/front-side-review/.

## Real GPU qualification

RTX 3060 Forward+, 49152 source hairs, 798x571 viewport, same pose, radius, illumination, optical occlusion 0.5 and coherent material for both modes. 61/61 assertions on front and left. Mode 9 relaxes 7990/45491 candidates, 2307 changed-input strands protected; displacement <=0.759 mm; occupancy energy 1636.177441 -> 1622.358905 (-0.845%), projected mass 946.654050 -> 946.596016. Triangles 3379676 -> 3380214, vertices 1819704 -> 1820040, no omitted sources. The small topology change comes from refitting the existing interior cards, not additional tube faces.

| View | Mode 7 geometry majority | Mode 9 geometry majority | Mode 7 skin majority | Mode 9 skin majority |
|---|---:|---:|---:|---:|
| Front | 66.7246% | 66.6749% | 13.8000% | 13.8165% |
| Left | 94.8592% | 94.9667% | 1.7728% | 1.7603% |

Fixed 4x4 regional grid (rows top to bottom, columns image left to right, only tiles with >=100 scalp mask pixels): mode 7 frontal top row 97.7–100.0%, second row 30.8–60.0%; mode 9 top row 97.4–100.0%, second row 29.8–60.1%. Weakest front tile r2c2: 30.83% -> 29.80%. Weakest left tile: 10.77% -> 10.92%; includes hairline transition. Whole-mask front geometry proxy decreases 0.05 percentage points and side increases 0.11 points. Visual inspection confirms little discernible improvement. The projected occupancy energy is not a suitable acceptance metric by itself. Retain the optional comparator, do not change defaults. The real issue is the frontal shaft/root transition, not global density or the crown. Regional tiles are image-relative rather than anatomical regions and are not optical coverage. Next: isolate the dense frontal band from intended hairline transition, evaluate head-local curve shapes and root/shaft projected overlap with actual visibility feedback, preserve pins and authored style. Master 98304, other morphologies, temporal behavior, collision and runtime performance remain unqualified.
