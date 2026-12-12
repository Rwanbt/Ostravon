# Groom Studio — bounded secondary motion and atlas playback

## Usable Studio motion preview

Physics page: enable GPU ribbons (11–14), check `Mouvement secondaire GPU · boucles préservées`, then `Simuler l'échantillon`. Rotation de tête test starts automatically; disable it to reset the pose without stopping the preview. Stop simulation restores the static renderer. The original CPU and additive guide transfer experiments remain available separately. No attachments or authored groups supported, no collisions, no XPBD claim. This is a deliberately bounded secondary motion preview, not a physical solver.

A 120 Hz critically damped scalar inertial spring responds to signed head-local angular acceleration; angle ±0.12 rad, speed ±2 rad/s, acceleration ±120 rad/s². Each fibre is rotated rigidly about its first edge in the vertex shader; both root knots remain fixed and every pairwise distance is preserved (apart from floating point). Only one scalar and the rigid head transform change; no per-frame curve upload or geometry rebuild. Teleport, long frame and zero-dt pose resets are supported. Root skin coverage remains active; static optical volume and strand shadows are disabled while moving. No runtime default or gameplay changes.

Actual RTX3060, Forward+, native 798x571 MSAA4, independent 4C mode 14, 18,432 fibres. 180 poses at 60 Hz (120 moving, 60 settling), all resident, 386/386 assertions. CPU prepare 0.618 ms, pose median 0.170 ms / P95 0.264 ms; GPU median 1.974 ms / P95 2.239 ms. Peak angle 0.02008 rad, sampled 256 fibres maximum displacement 0.273 mm; sampled CPU reconstruction edge length error <=0.114 µm, pinned knots exact. Settled angle -0.00000326 rad. This small amplitude is intentional; does not demonstrate long-hair swings or individual collisions. Previous additive XPBD test 99 ms median used different motion and constraints, so this is not an equivalent-quality solver speedup. [Motion images](groom-review/gpu-ribbon-macro-4c.jpg).

## Atlas playback

A real 13-view atlas can now be displayed using one camera-facing quad (two triangles), with nearest captured angle selection and scene depth test. Loader validates manifest, IDs, physical scale, atlas dimensions, basis and rects. Bounded alpha association choice. Ellipsoid depth proxy is approximate, not captured depth. Fixed illumination, no relighting, animated silhouette, view blending or runtime default. The original 4C atlas was baked without body occlusion, so the proxy can incorrectly place rear hair over the face. Flat quad hides much of the hair behind the head. [Original playback comparison](groom-review/gpu-impostor-playback-4c.jpg).

Original atlas GPU test: 54/54 checks, exact fixture IDs/radius/bounds matched (not full geometry hash). Full/quad GPU P50 1.605/0.314 ms at 177.43 projected px and 1.436/0.294 ms at 74.44 px, 60 frames/condition. Visible primitives 1,547,900 vs 36,478 including the body, difference 1,511,422. This measures a viewport, not multiplayer FPS. Near-view normalized display RGB error front 2.871 (depth proxy) vs 0.651 (flat), left/back/top 0.283/0.283/0.192 proxy. The original proxy is not acceptable frontally.

## Head-occluded atlas correction

Opt-in `--occluded` capture bakes the current skeleton pose of the opaque body as a black matte in the isolated camera scene, and captures identical shaded and white-mask hair passes against black. Depth testing hides rear hair behind the head. Linear-tonemap display RGB is approximately unpremultiplied in linear space using white-mask coverage. This is an 8-bit reconstruction, not physical transparency. The original hair-only capture remains unchanged. This correction still does not contain real per-pixel depth, dynamic illumination or transition interpolation.

Final occluded playback: 54/54 GPU assertions, 18,432 source IDs and 13 views, 1040² RGBA8 (4,326,400 raw bytes). The frontal bleed is visibly removed at the tested directions. Normalized full-frame display RGB error versus full reference (previous proxy / occluded proxy): 0.95 m front 2.8713/0.3200, left 0.2826/0.2483, back 0.2829/0.2695, top 0.1918/0.1915; 2.1 m front 2.7092/0.2376, left 0.2680/0.2348, back 0.2537/0.2356, top 0.1781/0.1786. Error normalization uses the full-vs-bare effect, not a perceptual or physical metric. Separate captures; no claim of general silhouette fidelity. Final GPU median reference/quad 1.680/0.309 ms at 177.43 px and 1.434/0.295 ms at 74.44 px (60 frames each, same-run comparison). Approximate silhouette and color remain, especially oblique views; nearest-view tile switches and static light not production-qualified. [Corrected captures](groom-review/gpu-impostor-occluded-ab.jpg).

## Reproduction

From project root, set OSTRAVON_HUMAN_CAPTURE_DIR to an absolute output directory:
- `godot --path . --rendering-method forward_plus --script tests/human_groom_ribbon_macro_probe.gd -- --profile=9 --coils --lod-cache-comparison`
- `godot --path . --rendering-method forward_plus --script tools/human/groom/capture_hair_impostor.gd -- --tile=256 --occluded`
- `godot --path . --rendering-method forward_plus --script tests/human_groom_impostor_playback_probe.gd -- --profile=9 --coils --lod-cache-comparison --atlas=<absolute capture directory>`

Local raw data under build/human/groom-backend-audit relative to repo: ribbon-macro-4c, impostor-playback-4c, hair-impostor-4c-occluded, impostor-playback-4c-occluded. Playback is a tested reusable Node3D/CLI diagnostic, not yet a Studio production LOD. Next integrate explicit bake/load and distance/view transitions for matching grooms, and test H5 multiple characters; avoid further single-fixture tuning. H4 secondary motion usable for unattached curls, full physics remains open.

Final CPU checks: 397 macro, 13 capture, 23 playback, 40 Studio. GPU checks: 386 macro and 54+54 playback. Import succeeded.
