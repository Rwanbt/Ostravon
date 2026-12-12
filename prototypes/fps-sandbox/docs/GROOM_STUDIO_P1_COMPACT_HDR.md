# P1 — compact independent 4C coils and linear HDR optical density

Baseline 82a091c, all six remote checks green. P1 tracking #65/#69; draft PR #80. Two opt-in Studio experiments; no gameplay default, profile schema or authored guide changes.

## Geometry

Mode 15 "Rubans GPU · 4C compactes indépendantes (exp.)" uses IndependentCoils.apply(source,eligible_parents,true). Mode14 remains byte-equivalent default generator. Compact tangents are independently phased, with a bounded source-height envelope, drift and regional normal.y proxy, two bounded attempts and a local root-plane guard. Keeps source IDs, parent/pins/protected groups, widths, first edge and per-segment arc lengths. No anatomical collision solver. Separate exact cache key, original mode keys retained. No persistent or automatic gameplay promotion.

CPU real OGR1 master 98304 x42: all accepted, max segment error 0.05984µm, total length error 0.61467µm. Mean root-normal height source 8.755mm, mode14 24.579mm, mode15 9.241mm. p10/50/90 source 6.691/8.779/10.777, compact 7.054/9.219/11.440. World-Y mean source 3.604/old 11.088/compact 5.728mm. Cold generator old 10.777s vs compact 16.023s (single local run). Actual OGR1 fixture has synthetic parent labels; protected semantics separately tested. No native 98k compact GPU run yet.

Actual RTX3060 Forward+ 18432 x42 at 120mm nominal length, physical radius 40µm, same head, source recipe, pigment, camera and MSAA4/spatial 200% 798x571. Mode14 vs mode15 cold 10.694/12.629s, regeneration 1.874/2.936s; single runs, no FPS claim. All 18432 accepted. Geometry-majority coverage (display signal, not literal physical opacity):
| view | mode14 | mode15 |
|---|---:|---:|
| Front dense 7–18mm |65.86%|96.52%|
| Front whole|64.29%|79.71%|
| Left whole|84.81%|91.58%|
| Back whole|91.09%|98.31%|
| Top whole|92.88%|98.71%|

[Actual A/B](groom-review/p1-compact-coils-ab.jpg). Lower envelope, less visible gaps and coherent plates at this density. Hairline still too regular; compact output looks short and relatively uniform, individual microstructure and scalp clearance remain unqualified. More CPU work than mode14. No inflation of fibre diameter.

## Optical encoding

New checkbox in advanced material "Densité optique HDR (exp.)". Density.bake option hdr_tau=true, scale max(4,peak), linear normalized RH binary16 with same texture dimensions and shader trilinear filtering. Default bytes verified against pre-edit dense fixture SHA; sparse unchanged. Separate encoding cache identity, strength updates reuse active texture. Shader decodes linear R*scale instead of clamping per-cell tau to 4; accumulated path and ambient exponent bounds remain, not physical directional transport. Atlas appearance identity includes HDR mode, old baked atlases must be regenerated if rejected. Render setting transient, not persisted in profile.

Actual native 98304-fibre original 4C master: same exact source token/mesh-free geometry, material, deposited mass 0.755660483m², 40³ grid 3983214 samples, peak 23.1271. Old 2340 clipped voxels, encoded error 38.4658%; HDR zero clipped, error 0.03518%; bake 9455.895/9908.475ms. Both RH 16-bit. No additional storage. [Master A/B](groom-review/p1-master-optical-hdr.jpg). Shading changes subtle because accumulated extinction is still bounded; plate-like geometry remains in original source. At 18k compact, peak below 4; HDR correctly retains scale4. Dense synthetic test peak96.28, old error86.748%, HDR .032582%. Isotropic proxy, not calibrated light transport.

## Cross-style matrix

Actual Forward+ 18432 fibres each, original ribbon path except compact 4C. [Review](groom-review/p1-style-matrix.jpg). Nominal lengths: straight 45mm, 2B 280mm, 3A 120mm, 4C compact 120mm. Front dense signal 25.59/17.73/25.40/96.52%; front whole 43.23/38.37/44.15/79.71%. Other styles remain too sparse at this density; long style shows straight-looking drape/limited curl and side coverage, short front has visible scalp, 3A macro shape still clumped. These are reference captures, not final presets or accepted quality. No wide/narrow head or pigment sweep, attached style, or production performance test in this checkpoint.

## Validation

8 CPU suites: 49 HDR, 15 compact (with historical actual sample fixture), 26 optical Studio, 43 direct ribbon Studio, 45 fibre LOD, 23 source cache, 286967 optical density (per-voxel assertions), 367 preview cache = 287535 assertions, zero failures. 6 actual GPU-mode probes: master HDR40, mode14 33, mode15 42, straight/2B/3A 31 each =208. CPU full OGR1 master 15/15 separately. Import clean. GPU runs concurrent with some CPU tests, cold timings observational only. No regression in old modes, no export/merge in this checkpoint. Logs and PNGs in build/human/p1-quality-1797098463. Reproduce: OSTRAVON_HUMAN_CAPTURE_DIR=<abs-dir> godot --path . --rendering-method forward_plus --script tests/human_groom_gpu_ribbon_studio_probe.gd -- --profile=9 --p1-review --compact --hdr-comparison; original master replace --compact with --master; mode14 --coils. Additional --length=0.045 or 0.28 and --profile=0/2/4. CPU compact oracle full run with --require-actual --master if the historical binary is available.

Next: broaden reference recipes, correct root distribution/part and directional drape for straight and wavy/3A, then optical transport/pigment and attached styles. P1 remains open.
