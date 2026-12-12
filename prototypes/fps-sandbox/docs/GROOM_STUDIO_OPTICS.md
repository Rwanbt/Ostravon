# H2 — Pigmentation and illumination qualification

## Scope

Qualify the existing artistic RGB absorption and R/TT/TRT-inspired response, not a measured hair BSDF, spectral transport, physically calibrated transmission or photorealism. No production shaders, renderer defaults or authoring documents changed.

Neutral anatomical natural groom, independent roots, mode 7 and full tube reference, nominal radius 40 µm, same density/width/flow/hairline/micro-clump setup as the previous sampling probes. Default 49,152 sources; optional --small 18,432. Actual Forward+, output 798×571, spatial 200% / MSAA4, TAA off, camera 0.43 m, FOV 43°, front and left. Camera interpolation disabled only in this test, manual draw with eight settling frames; no GPU timing claim. Three representations: coherent core and legacy core (same mode-7 mesh), full tube reference (mode 0, same source curves, widths, barycentric bindings and document, different geometry). No changes to the common advanced tube material except selected uniform settings. Root backing remains active and its pigment is synchronized. Fixed optical volume identity is checked during each main matrix; optical density is intentionally disabled/re-enabled during the isolated occlusion controls.

Five authored test pigment combinations, not measured pigment concentrations:

| ID | Picker RGB | Melanin parameter | Redness parameter |
|---|---|---:|---:|
| Blond | #D7B579 | 0.12 | 0.12 |
| Brown | #654321 | 0.45 | 0.20 |
| Black | #24201D | 0.90 | 0.05 |
| Red | #B45C29 | 0.32 | 0.85 |
| Gray | #B8B8B8 | 0.04 | 0.00 |

Four existing studio presets (reference, soft studio, backlight, lateral) at intensity 1, no extra shadow maps. They are synthetic directional-light rigs, not natural outdoor HDR environments. The manifest records light direction, color, energy and ambient settings. Main matrix at transmission 0.22 and optical occlusion 0.5. Brown and blond, front view: transmission 0 and 0.5 under backlight; optical occlusion 0 and 1 under lateral light. Compare each to the corresponding baseline, not to an unrelated light. Legacy core does not implement these advanced controls itself; surrounding tubes still respond. Capture a baseline repeat after the sweep.

## Image analysis

Separate diagnostic images: unshaded blue body, black background, green core, red tubes; reference full tubes green. Core debug emission retains the real atlas/alpha hash. Use a strict displayed channel threshold >100 and dominance >30, intersect both layered diagnostics and green reference. Two common pixel masks (core-dominated and tube-dominated). Mixed pixels excluded; this is a conservative screen-space label proxy, not a measured material fraction. The mask is kept fixed for every pigment and light. Quantify displayed mean RGB, Pillow Rec.601 luma, P50/P95/P99 luma, near-white/near-black fractions, matched-pixel RGB MAE and signed luma differences. These are 8-bit display-space quantities, affected by shading, coverage and background; no radiometric interpretation. Legacy/coherent comparison isolates a shader switch on identical geometry. Mode-0 comparison additionally includes representation differences, so cannot prove physical material equivalence. No score threshold is imposed without calibration. Analyzer rejects missing/duplicate conditions, insufficient shared ROIs and non-identical repeated baseline images.

## Reproduce

From the Godot directory, with an absolute capture directory and isolated XDG_DATA_HOME:
```sh
OSTRAVON_HUMAN_CAPTURE_DIR=<absolute-dir> godot --path . --rendering-method forward_plus --script res://tests/human_groom_optics_probe.gd
python3 tools/human/groom/analyze_optics.py <absolute-dir> > <absolute-dir>/optics-analysis.json
python3 tools/human/groom/test_analyze_optics.py
```

Local data: build/human/groom-optics/half/ and half.log. Standalone GPU probe, not a headless CI test.

## Qualified results

RTX 3060, Godot 4.7.2 Forward+, 49,152 sources. 419/419 assertions, 153 PNGs (120 main matrix, 24 controls, six labels, three repeats). All three repeated baseline images are pixel-identical. All representations preserve source IDs, curves, widths, barycentric bindings and document, zero omitted sources. Layered mesh 3,379,676 triangles / 1,819,704 vertices, 11,943 core sources; reference 4,423,680 triangles / 2,359,296 vertices. Coherent and legacy share the same mesh object. Front layered labels are pixel-identical; left labels differ by one pixel at (322,466), full-frame RGB MAE 0.0000205/255. The common masks contain 2,033 core / 29,019 tube pixels front and 3,779 core / 69,906 tube pixels left. One differing diagnostic pixel does not change the common-mask protocol or justify a geometry change claim.

Median RGB MAE vs full tube reference, displayed 0–255:

| Region | View | Legacy | Coherent | Coherent lower error |
|---|---|---:|---:|---:|
| Core | Front | 53.294 | 5.995 | 20/20 |
| Core | Left | 53.254 | 5.998 | 20/20 |
| Tube | Front | 5.391 | 1.092 | 20/20 |
| Tube | Left | 6.836 | 1.309 | 20/20 |
| Core | Both (40 cases) | 53.254 | 5.995 | 40/40 |
| Tube | Both (40 cases) | 5.753 | 1.195 | 40/40 |

Combined core median error drops 88.74%; tube median drops 79.23%. This is improvement relative to an artistic tube comparator, not a physical reflectance error. No near-white luma pixels (>=250) in either common mask across the baseline matrix. Example mean luma on front core ROI under soft studio light:

| Pigment | Reference | Legacy | Coherent |
|---|---:|---:|---:|
| Blond | 125.77 | 192.08 | 137.20 |
| Brown | 57.33 | 104.80 | 60.76 |
| Black | 34.01 | 85.81 | 33.84 |
| Red | 81.55 | 134.66 | 88.05 |
| Gray | 127.95 | 195.75 | 139.47 |

Black and gray in particular show exaggerated planar glints in legacy and more consistent appearance in coherent. Under front-view backlight, changing transmission 0.22 to 0 / 0.50 changes mean core luma for blond by -2.77 / +2.14 coherent, -2.05 / +1.49 tube reference; brown -0.61 / +0.27 coherent, -0.46 / +0.14 reference. Legacy core changes only -0.26 / +0.18 (blond) and -0.05 / +0.01 (brown), because it has no direct transmission control and surrounding mixed tube contributions remain. Under lateral light, changing optical occlusion 0.5 to 0 / 1 changes blond core mean luma +26.85 / -13.00 coherent and +29.09 / -12.79 reference; brown +11.76 / -5.88 coherent and +12.90 / -5.81 reference. Legacy response is much smaller (+4.65 / -1.62 blond, +1.89 / -0.69 brown). The tube-dominated masks respond in the same expected direction. These observations demonstrate parameter responsiveness under selected conditions, not energy conservation or measured multiple scattering.

Visual inspection of review-soft-front.jpg and review-backlight-left.jpg: coherent suppresses bright ribbon striations across all five pigments, retains broad shading and backlight response. Light pigments still look rather uniform and matte, frontal hairline regular/abrupt, ends rigid and sparse, gray is a uniform tint rather than a mixture of pigmented and unpigmented fibers. No proof of calibrated hair reflectance, outdoors/HDRI response, physical gray distribution, realistic curl appearance, animation, or master cross-style coverage. Keep the existing coherent comparator and production defaults. Next H2: representative master cross-style coverage/fidelity and true outdoors-style lighting qualification as appropriate; H3 requires separate quality/cost comparisons.

Review sheets and all numerical evidence are local under build/human/groom-optics/half/.
