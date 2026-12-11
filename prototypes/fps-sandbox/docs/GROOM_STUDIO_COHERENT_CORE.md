# H2 — Coherent core shading

PR #74 merged into dev at 0bca9a3 after all six CI checks passed; this follow-up stays on feat/groom-layered-coverage, synchronized at ecc5cfb.

Optional mode-7 material toggle, disabled by default; active only with advanced fibre shader. Shared original pigment depth, longitudinal lobes and local directional optical density functions extracted into hair_optics_common.gdshaderinc. Core shader uses the same material parameters and optical volume; a cosine-weighted half-cylinder integral approximates direct-light normal response and a representative radial normal is used for environment lighting. This is not a calibrated BSDF, exact cylinder geometry or multiple scattering. Atlas R remains the original projected tone approximation; UV2.x supplies normalized longitudinal arc independently of atlas coordinates. Alpha, atlas, mesh topology and authored groom are unchanged by material switch. No new fibres, shadow coverage or collision solution. Legacy material restored when disabled or using the basic shader.

## Qualification

Godot 4.7.2 import successful; corrected unsupported return in light() then final headless suite 44/44 without shader errors. Actual RTX 3060 Forward+ 49/49 at 49152 sources, viewport 798x571, front only, same lighting/pose and optical occlusion 0.5. Reproduce: OSTRAVON_HUMAN_CAPTURE_DIR=<absolute path> godot --path . --rendering-method forward_plus --script res://tests/human_groom_coverage_layers_studio_test.gd -- --capture --front-only --coherent. Evidence build/human/groom-coherent-core/front-review/ and manifest.

Reference and legacy mode-7 color PNG hashes identical to previous checkpoint. Legacy/coherent geometry and layer diagnostic PNGs identical SHA-256; both 66.72458% geometry majority, 13.79995% skin majority, 3379676 triangles. Upper crown ROI x=[278,520), y=[75,170), green-dominant pixels in the geometry diagnostic, N=18021: display-space weighted RGB brightness (0.2126 R + 0.7152 G + 0.0722 B, byte scale) mean 76.23 -> 58.58; p95 114.73 -> 80.94 (-29.45%). This exploratory fixed-ROI metric is not a physical luminance or a realism score. Visual inspection: conspicuous bright planar streaks largely suppressed on this view, scalp still visible. No coverage improvement expected from material-only changes.

Remaining: other lights, colors, morphologies, viewing angles and temporal stability; explicit top/finishing geometry and actual frontal coverage; master 98304 mode 7 and GPU performance not qualified. No gameplay or animation changes.
