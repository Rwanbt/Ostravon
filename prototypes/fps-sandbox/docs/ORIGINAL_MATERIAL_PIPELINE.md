# Original Material Pipeline — M0/M1 and first M2/M3 slice

Status: technical prototype, not artistic or runtime qualification. Issue #68.
Originality requirement updated 2026-12-11. No third-party image is used by the original recipes.

## Migration M0
- Schema 2 retains the 17 legacy IDs and adds cobble_stone and plaster_aged (19 logical entries, not 19 qualified masters).
- 13 entries pending, 3 original candidates, 3 native provisional masters. Legacy schema 1 downloaded assets migrate to pending, never automatically to a production visual.
- 14 historical CC0 sets moved to assets/materials/references; their original hashes and sizes are checked by sync_materials.py, which now writes only to the reference directory. The old catalogue remains tools/materials/reference_catalog.json. Explicit lab-only A comparison. No references or source authoring assets in client/server export filters.
- Original sources in assets/materials/source (ignored by Godot, not Git); runtime derivatives in assets/materials/library. Visuals are not needed by logical catalog, and pending entries return null.

## M1 — original recipes and preparation
The local model folders inspected (ComfyUI checkpoints and diffusion_models) contained no image models. Existing NumPy/Pillow in the ComfyUI Python environment are used on CPU; no dependency installed and no GPU workload initiated. These are authored procedural candidates, not diffusion-generated photographs. Licence of project-authored outputs remains to be ratified before publication (no license file identified at repo root).

Three 1K candidates:
- brick_red: 1.6 m square, 8 × 20 bricks (200 × 80 mm module), staggered even row count, 12 mm maximum height amplitude, periodic chipping and mortar.
- cobble_stone: 1.6 m square, jittered periodic cells, 18 mm amplitude, independently derived stone and joint masks.
- plaster_aged: 2 m square, 4 mm amplitude, periodic mineral grain, flakes and patches.

Each source has albedo, 16-bit height, AO, roughness, metallic and mask. The source manifest records actual seed, algorithm, tool versions, SHA256 for source/runtime and recipe files, physical scale, seam metrics and candidate status. Runtime: lossless albedo, OpenGL normal from periodic metric differences of saved 16-bit height, ORM, inverted 8-bit depth; the depth is for preview only, not enabled on the native master. No luminance-to-height shortcut. Generated resources retain UV for structured masters and native world triplanar for organic master. Physical/acoustic rules unchanged. This first implementation supports square sources only.

### Commands (from prototypes/fps-sandbox)
Use Python with NumPy and Pillow (already available in the local ComfyUI environment):
```sh
python tools/materials/build_originals.py --generate
python tools/materials/build_originals.py --reproduce
python tools/materials/test_original_pipeline.py
python tools/materials/sync_materials.py
godot --headless --path . --editor --import
python3 tools/materials/configure_imports.py --apply
godot --headless --path . --editor --import
python3 tools/materials/configure_imports.py
```
Generation is absent-only, verification refuses changed files; reproduce builds in a temporary directory and compares exact output hashes. All three reproduce bit-for-bit on this machine. Do not overwrite or silently regenerate an accepted source: version the recipe and archive the previous source.

An experimental organic-only preparation CLI accepts a declared original RGB square sRGB image and a NEW output directory:
```sh
python tools/materials/prepare_original_albedo.py own_image.png output_candidate \
  --origin "authoring workflow and model/version/seed if known" \
  --rights "verified source/model/output terms" --confirm-original
```
It preserves input bytes, applies conservative linear-colour illumination correction and symmetric edge crossfade, exports metrics before/after and hashes. The provenance declaration is not legal verification. It does not derive PBR from RGB or solve arbitrary structured images. No generative model was used in this lot. Image quilting/minimum-cut, pattern-aware joint detection/warp on AI images and a full external-input PBR assembly remain unimplemented.

### Seam diagnostics (quantized runtime maps)
P95 wrap difference / P95 interior difference, and gradient ratio. Provisional target <=1.5, not a ratified production threshold. Max across axes/maps:
| Candidate | Value ratio max | Gradient ratio max | Diagnostic |
|---|---:|---:|---|
| brick_red | 0.273 | 0.818 | below provisional target |
| cobble_stone | 2.895 | 3.000 | fails; revise before qualification |
| plaster_aged | 1.000 | 1.000 | below provisional target |

A periodic construction can still show concentrated wrap gradients and repetition; never equate periodic topology or a statistical pass with invisible seams. All masters remain candidates. A visual inspection of offline albedo/depth contact sheet shows clear procedural appearance, not yet the requested photorealism. No GPU proof in this session.

## M2 — first shader slice
- structured_macro.gdshader: smooth world-space macro modulation with unchanged metric UV/joints, one sample per PBR map, wetness and normal controls.
- organic_stochastic.gdshader: original triangular lattice blending, translated (not rotated) samples, consistent weights and offsets on all channels, explicit gradients computed before discontinuous coordinates, decoded/renormalized normals, macro modulation. Three samples per map. Not a complete hex-tiling implementation and not yet GPU cost/visual qualified. Restrict to organic texture and metric UV; rejects triplanar, structured pattern, foreign/mixed source maps.
- Native triplanar remains reference for organic geometry. POM is deferred until GPU proof; no silhouette clip or fake depth as collision. No stochastic triplanar combination. No new megashader.
- These are lab candidates, not applied to existing maps. Runtime shaders not actually compiled/rendered on Forward+ during this session; headless verifies resource and API wiring only. Need inspect Godot graphical compilation, normal convention, derivative stability, wetness, mip shimmer and cost.

## M3 — lab additions
Original candidates by default (brick initial). Pending visual has no fake fallback sphere; explicit CC0 reference optional on side A only. UV plane and 20 m wall, original native vs macro/stochastic modes, macro amount, wetness/tint/AO/normal, depth and 1/2/4/8× mosaic map preview. Stochastic disabled for structured materials. On normalized UV planes the adapter multiplies tile scale by actual plane size. Sphere and cube are artistic previews, not guarantees of metric UV scale. Reference materials retain their own historical tile size; A/B comparison is illustrative. Export JSON records active variation mode. The full distance/adjacent modules/terrain proof and GPU benchmarks remain open.

## Handoff
Keep issue #68 open. Before using these materials in game scenes: correct cobbles, obtain truly photorealistic original source images and correlated maps, validate real render under several lights, measure dedicated GPU baselines and get artistic review. Then POM, architectural masks/trims/decals, terrain layers/chunks and extension to 12–18 qualified masters. No code commit or push without human review; no automatic merge. Historical evidence in MATERIAL_FOUNDATION.md and material-evidence relates to the old CC0 prototype, not the new originals.

## Verification performed in this session
- Five offline Python tests (deterministic source, metric normals and orientation, positive/negative seam fixture, organic corrector, immutable source/CLI).
- Three candidates reproduced bit-for-bit; 14 reference sets verified against original lock; 54 Godot import sidecars verified.
- Godot 4.7.2 import, catalog 102/102, visuals 153/153, lab 32/32, settings 188/188, World Physics 60/60, acoustic materials 16/16: 551 assertions, zero failures.
- Both Linux packs built and loaded from outside the source tree. Logical catalog 19 entries in both. CC0 references and authoring sources absent in both. Original resources and all three variation shader resources present in client and absent in server. Client 27 MiB, server 14 MiB (rounded on disk).
- No full regression rerun, network probes, Windows, Mobile or GPU render executed for this revision. GPU was shared with other active processes; do not reuse historical CC0 GPU numbers.

## Structured paving revision 2 — 2026-12-11

User feedback: the first paving image lacked a regular, controllable repeatable layout. The Voronoi version was periodic mathematically but had concentrated edge gradients and an irregular topology. The replacement is an original metric running-bond grid, 10 columns × 10 rows (100 stones), 160 mm pitch, half-stone row stagger, phases 0.25/0.5 in cell units. The even row count preserves the stagger across tiles. Continuous periodic warp is bounded, with per-stone dimensions, bevel, chips, mineral grain and relief. All maps derive from that common layout. No border crossfade. The previous revision, manifest, exact source/runtime files and hashed authoring tools are archived under assets/materials/source/history/cobble_stone/v1 (outside Godot import/export). ID and metric tile size preserved. V2 manifest records revision and layout.

| Runtime map | V1 max edge ratio | V2 max edge ratio |
|---|---:|---:|
| Albedo | 1.889 | 0.167 |
| Normal | 1.556 | 0.628 |
| Depth | 2.895 | 0.071 |
| ORM | 2.250 | 0.200 |

Max gradient ratio improves from 3.000 to 1.000. All V2 quantized runtime maps pass the unchanged provisional 1.5 value/gradient gate. Offline contact sheet (V1/V2 and 6x2 tiled V2) was inspected: regular pose is legible; remaining aesthetic limitation is a procedural appearance. Statistical pass is not equivalent to photographic or visual runtime qualification.

The structured macro shader has an optional grid-aware colour factor for cobble_v2 only. It uses unwrapped cell IDs (not IDs modulo the source tile), a conservative joint fade and derivative-based distant fade. No texture-coordinate displacement and no additional texture fetch. Its real GPU cost and visual output remain unmeasured. Module UVs must remain phase-continuous; this is not a world-space projection. Other recipes receive zero grid variation.

Lab: horizontal 2 m and 20 m samples; angle above ground 15–80 degrees, matched A/B cameras; per-stone strength 0–0.20 active only in compatible macro mode, export effective settings. Probe includes native / macro / macro+grid 20 m floor comparisons; not run on the shared GPU. POM is still deferred.

Verification: seven Python tests including signed tile translations, stagger, exact V1 hashes and per-map V2 ratios; all three masters reproduced byte-for-byte; 54 import sidecars; Godot catalog 102/102, visuals 160/160, lab 39/39 (301 assertions). Render probe check-only. No full regression or GPU render executed. No new dependencies, no existing scene changes, no code commit/push.

## Structured POM revision — 2026-12-11

Implemented an original bounded UV parallax occlusion shader for structured masters only. Depth convention 0 top / 1 bottom, physical relief divided by effective tile size (12 mm brick / 18 mm paving at 1.6 m reference repeat). 8–32 maximum steps, adaptive to view angle, last-bracket interpolation, explicit pre-displacement texture gradients. All PBR channels and stone colour grid share the displaced coordinate. Fade between 6 and 12 m, fade near tangency and large screen footprints, maximum UV ray length 0.12. No silhouette/depth buffer/collision changes or self-shadow approximation. Requires square isotropic authored UVs with no offset and phase continuity between modules; refuses triplanar, organic, nonfinite parameters and mismatched maps. Separate macro shader shares grid and sampling gradients; at zero POM relief its image is identical in the tested scenes.

Lab: fourth variation mode Macro + relief POM; strength 0–1.5, maximum steps 8/16/24/32, effective settings in export; unsupported modes disabled. Art-directed repeat multiplier changes relief UV scale; normalized mesh extent does not. No new texture source or changes to V2 paving maps in this lot.

Actual render smoke: Godot 4.7.2 Forward+ Vulkan software llvmpipe LLVM 21.1.8, 480x360, eight captures (brick/paving macro, zero and full POM, plaster macro/stochastic). Zero strength pixel-identical to macro for both structured masters; nonzero POM differs. Mean absolute RGB differences (8-bit, whole frame) paving 1.58/1.64/1.63 and brick 2.40/1.95/1.83. Visual review of comparison shows stable structured pose but still procedural material appearance. This is compilation/render proof, not a hardware performance benchmark or full artistic qualification. No RTX timing claimed. Capture hashes in docs/material-evidence/pom-software-render.json; local captures in .godot/parallax-render-proof. Probe tests/material_parallax_render_probe.gd.

Validation: 332 Godot assertions (catalogue 102, visuals 183, lab 47), all passed. Linux client/server packs built and loaded outside source tree; POM shader, grid include and depth map client only, all 19 logical IDs retained on server, CC0 reference library and source masters excluded from both. No full regression rerun. Next: photographic original sources with controlled topology, artistic qualification, hardware budgets, module phase continuity and contextual masks.

## Generated plaster image candidate — 2026-12-11

An original 1254x1254 RGB aged mineral plaster image was generated in ChatGPT (generation id 296f1238-4f14-41c2-b55a-f6144cdd0b22; seed unavailable). No library pixels or local diffusion weights used. The exact source is preserved in the transfer candidate. A new review-only preparation tool, tools/materials/prepare_generated_plaster.py, consumes source overscan and makes a 1024x1024 tile by contiguous-neighbourhood overlap along both axes in linear colour; no reflected border. Conservative broad planar detrend, not a physical de-lighting claim. 230 px overscan per axis for this source. Estimated bounded high-frequency relief, roughness and AO from the prepared signal; 16-bit height, normal from metric periodic gradients, inverted 8-bit depth and ORM with zero metal. These are artistic estimates, not measured PBR or independently recovered geometry. The authoring scale remains 2 m and relief amplitude reference 4 mm.

Actual candidate was built and checked in the ChatGPT execution environment (NumPy 2.3.5, Pillow 12.3.0). Maximum wrap value/gradient ratios: albedo 1.037/1.059, height16 1.092/1.054, normal 1.000/1.026, ORM 1.000/1.077, depth 1.077/1.059. All below the unchanged provisional 1.5 gate. The 4x4 mosaic was inspected; large-scale repeated features remain perceptible, so stochastic variation remains appropriate. A statistical pass does not imply absence of visible seams or artistic qualification.

New tools/materials/stage_generated_plaster.py verifies identity, exact recipe and file hashes, dimensions, channel modes, normals/depth reconstructed from saved height, ORM bounds and recalculated seam gates; --stage copies to source/candidates/plaster_aged/generated_<hash> without replacing production assets. Six preparation tests, three staging tests, seven existing original-pipeline tests passed on the worktree. Actual candidate verified by the identical staging script in ChatGPT environment. Both script hashes match between environments. No Godot runtime changes in this lot.

Transfer blocker: Chat On Steroids save_image attempted twice, both failed because the tool could not associate this chat with its browser tab. A verified ZIP (Ostravon_Enduit_Original_PBR_Candidat.zip) containing exact original, five derived maps, manifest, two scripts and mosaic has been prepared in ChatGPT. It is not yet on the local worktree. The current plaster_v1 stays unchanged. After the candidate folder is available locally, run from prototypes/fps-sandbox:
```sh
~/ComfyUI-Installs/ComfyUI/standalone-env/bin/python tools/materials/stage_generated_plaster.py /path/to/candidate --stage
```
This stages only for review; a separate lab preview/promotion path and GPU/artist review are still required. No code commit/push/merge, no third-party assets, no new model installation. Distribution rights remain subject to project review.

## Local generated-material review — 2026-12-11

Added editor-only candidate discovery and preview for plaster_aged. The staged folder names carry the original SHA256 prefix. The loader checks identity, recipe digest, declared provenance, manifest/map hashes, file sizes, PNG headers and 1K dimensions before decoding; exact validated bytes become memory-only ImageTextures with mipmaps (renormalized normals). It does not replace the offline Python semantic and seam checks, certify rights, or confer artistic qualification. Raw preview textures are uncompressed; do not infer production texture memory or performance.

The lab shows the current master on A and the selected generated candidate on B; the CC0 comparison is disabled while reviewing. The existing controls and macro/stochastic modes work on the exact loaded review textures through a lab-only adapter; the production adapter still rejects them. Depth preview and separate hash-identified review JSON export included. Reload revalidates the bytes; missing or changed candidates revert to the master with an explicit status. The other catalog IDs remain unchanged. No promotion button or implicit import.

New ZIP importer extracts only allowlisted candidate maps and manifest, rejects unexpected entries within candidate/, enforces size bounds and invokes the full existing Python validator; bundled code is not extracted or executed. From prototypes/fps-sandbox:
```sh
~/ComfyUI-Installs/ComfyUI/standalone-env/bin/python tools/materials/import_generated_plaster_zip.py /path/to/Ostravon_Enduit_Original_PBR_Candidat.zip
```
Then open Material & Shader Lab in editor build, select Enduit vieilli, Actualiser les candidats and select the generated revision. The source folder stays outside Godot's imported assets and exports. The loader intentionally supports only the current plaster recipe; other generated material families need separate contracts.

Verification: targeted Godot 539 assertions (catalog 102, visuals 183, lab 47, generated review 19, settings 188), all passed. Review test is registered in the normal scenario list and uses disposable user data; rerun also passed all 19 assertions with an actual Python-staged synthetic fixture copied into isolated test data. Three new ZIP tests passed. Real generated archive independently revalidated in ChatGPT environment, source SHA256 539e0518ac8dc3a98b704adb8a27cbda25c1a326ed396a3f068eb08ef4d83c61, but not present in the local worktree. save_image retry again failed (chat/browser association).
Linux client/server packs built and independently loaded, source files absent in both; review script present only client (editor feature guard prevents access in released builds). Four software Vulkan Forward+ captures at 320x240 (synthetic fixture master/native/macro/stochastic) and JSON evidence in docs/material-evidence/generated-review-software.json; distinct pixels confirmed. No hardware performance or actual generated material render qualified. No code commit/push/merge.

## Structured generated-surface review — 2026-12-11

The existing prepare_generated_pavers.py maps a stone swatch into the verified cobble_v2 grid. Added prepare_generated_bricks.py for the original aged_brick_v1 running bond (8 columns, 20 rows, 200 × 80 mm pitch). Deterministic independent swatch patches per cell, 180-degree rotations only for clay grain, periodic cell IDs, linear-colour composition using the exact canonical mask. Both recipes preserve pure mortar pixels and copy normal, ORM, depth, mask and height16 files byte-for-byte. This is a colour-only experiment: photographic micro-relief is not independently reconstructed.

stage_generated_structured.py checks the exact recipe, canonical manifest and geometry hashes, source provenance declarations, dimensions, and recomposes the albedo from the original swatch and seed; recalculates both seam ratios. It refuses altered geometry even with a rewritten candidate manifest. Staging is non-destructive and limited to the source/candidates tree.

The existing editor-only review loader now supports brick_red, cobble_stone and plaster_aged, preserving the previous plaster interface. The structured contracts pin the base-manifest digest, enforce canonical map hashes, and use the exact memory-only textures in macro and POM modes. POM retains calibrated metric relief (12/18 mm), paving retains its grid-aware variation. Stochastic mode remains forbidden on structured candidates. Production MaterialVisuals guards are unchanged. Switching catalogue IDs clears the selected candidate.

Commands (project directory, Python environment with NumPy/Pillow):
```sh
python tools/materials/prepare_generated_bricks.py clay.png /tmp/clay_candidate --origin "original authoring provenance" --rights "verified terms" --confirm-original
python tools/materials/stage_generated_structured.py /tmp/clay_candidate --stage
```
For stone, substitute prepare_generated_pavers.py. Select the corresponding material and refresh candidates in the lab. Only stage after the offline validator succeeds.

Verification: existing three paver tests and two structured tests passed; the latter includes both families, periodic signed coordinates, exact mortar pixels and forged-geometry rejection. Actual Python-prepared synthetic candidates passed both value and gradient seam gates (max value ratio brick 0.837, paving 0.930; threshold 1.5). Godot targeted 373 assertions passed (102 catalogue, 183 visuals, 47 lab, 19 plaster review, 22 structured integration probe). The integration probe takes a root with material-ID subdirectories containing validated staged fixtures. Both Linux packs built and loaded, source files excluded and server has no review script. No new GPU render or timings. No photographic brick/stone source transferred; tests use synthetic swatches, not artistic candidates. Existing masters unmodified; no code commit/push/merge.

## Structured microdetail candidates — 2026-12-11

Added structured_microdetail.py, a separate review-only schema 2 revision. Derive a bounded signed microheight estimate from a bandpass of log luminance of the validated colour candidate, restricted to fully solid faces with a three-texel joint guard and inside-only taper. Maximum absolute amplitude 0.30 mm brick / 0.45 mm paving. Quantize the combined height to a separate micro_height16.png and derive metric OpenGL tangent normals from it. Canonical mask, height16, POM depth, ORM and candidate albedo remain byte-identical; normals outside the affected derivative support remain byte-identical. This is a colour-derived artistic approximation, not measured microgeometry. No extra runtime texture sample, shader branch or POM displacement. The extra height map is authoring-only.

Preparation and validation require the original colour candidate; the new validator reconstructs the canonical colour-only revision in a temporary directory, invokes its full validator, then reproduces microheight and normals exactly and recalculates seam gates. Staging uses micro_<source hash prefix> alongside generated_<source hash prefix>. Existing schema 1 remains supported. The editor lab checks the pinned recipe and canonical geometry hashes, displays microdetail candidate status, uses the revised normal in native/macro/POM and exports review metadata. Offline semantic validation is required before staging; runtime loader is not a cryptographic signature or independent PBR solver.

```sh
python tools/materials/structured_microdetail.py prepare /tmp/validated_colour /tmp/micro_candidate
python tools/materials/structured_microdetail.py validate /tmp/micro_candidate
python tools/materials/structured_microdetail.py stage /tmp/micro_candidate
```

Measured on synthetic swatches: brick max absolute microheight 0.29993 mm, 61.48% height pixels changed, 65.29% normal pixels changed, max seam value/gradient ratios 0.837/0.845; paving 0.44990 mm, 64.99% height and 67.79% normal pixels changed, ratios 0.930/1.000. All below the same provisional threshold 1.5. Two new Python tests cover constant-signal identity, both materials, unchanged mortar/geometry, amplitude bounds, exact reproduction and rewritten-manifest normal tampering. Godot 395 targeted assertions passed (102 catalogue, 183 visuals, 47 lab, 19 plaster review, 22 each for colour and microdetail structured review). Four real Forward+ software Vulkan captures 320x240 with same POM settings show nonzero but small pixel differences; no artistic or hardware performance qualification. Evidence docs/material-evidence/structured-microdetail-software.json. Probe tests/material_microdetail_render_probe.gd.

No photographic stone/clay input found in the local incoming folder, no new image transfer, no production master mutation or code commit/push/merge. Next: transfer original swatches and verify their artistic appearance; do not extend speculative procedural detail in lieu of actual source qualification.

## Contextual weathering — 2026-12-11

Added a common opt-in context_weathering.gdshaderinc to macro, POM and stochastic UV variants. Four independent 0..1 effects: damp ground contact, dirt, moss patches and runoff from an authored world-space point. Ground height, damp height (0.1–3 m), runoff width and length are explicit metric parameters; oriented using geometric surface normal. Runoff is localized below the source and suppressed on horizontal faces. No extra texture fetch, UV displacement, normal/height modification or gameplay impact; procedural world-space noise is not free and must be profiled. Effective local/global wetness combined once. Defaults zero; branch exits before contextual noise. This is a material colour/roughness effect, not water simulation, geometry-aware growth or physical weather history. No edge wear inferred from arbitrary noise: authored geometry masks and trim/decal placement remain separate subsequent work.

MaterialWeathering.apply validates supported material IDs/shaders, finite world coordinates, intensity and size bounds before binding uniforms. The lab exposes a collapsible opt-in panel on supported UV shapes/modes; runoff slider disabled on floors; authored preview source and ground plane are exported together with effective amounts. Same path works for review-only candidates because the adapter operates on their already validated shader variants. No source asset or master changed.

Validation: 420 targeted Godot assertions passed (102 catalog, 183 visuals, 47 lab, 19 generated review, 25 new weathering, 22+22 structured colour/microdetail). Nine actual 320x240 Forward+ software Vulkan llvmpipe captures: dry/weathered/reset of brick POM, paving macro and plaster stochastic. Weathered differs from dry for all three; reset byte-identical to dry in each scene. Contact sheet inspected: wall base damp/moss, local runoff and patchy floor coverage visible; appearance remains procedural. Raw evidence docs/material-evidence/context-weathering-software.json; captures in .godot/weathering-proof. Linux client/server exports built and independently loaded; adapter and include present only client. No RTX timing, full regression, actual generated source qualification or production scene integration. No code commit/push/merge.

## Parcours technique M4–M6 — 11 décembre 2026

Retour utilisateur : les aperçus des trois pilotes sont trop flous et insuffisamment réalistes. Demande explicite de poursuivre le plan de bout en bout malgré ce défaut de réalisme. Les nouvelles ressources sont donc des candidats techniques, non des masters dont le réalisme est validé. La clarification utilisateur distingue explicitement le réalisme de la direction artistique. Aucun seuil de raccord modifié. Pas de pixels tiers.

### M4 : architecture

Façade de référence de 8 × 3 m, deux modules adjacents de 4 m, deux fenêtres 1,2 × 1,2 m et une porte 0,8 × 2,2 m effectivement ouvertes. UV métriques et masque UV2 partagé à l'échelle de la façade. Masque d'usure R8 512 × 192 avec mipmaps dérivé des bords et ouvertures réels : le raccord central n'est pas une arête exposée. Shader dédié enduit/brique, normales mélangées dans le même repère, usure et contexte optionnels. Ce n'est pas une géométrie de bâtiment de production : revers/révélations simplifiés, aucune collision ou simulation ajoutée, pas de POM dans ce shader de mélange.

Trim sheet original 1024 × 512 : deux rangées, 128 px actifs + 64 px de marge extrudée par côté, répétition U de 1 m, LOD limité et fondu vers moyenne à distance pour éviter le mélange des rangées. Trois cartes PBR + decal albédo RGBA original (générateur build_architectural_details.py). Quatre profils extrudés d'appui/linteau, deux Decal natifs de ruissellement sous les appuis, projection peu profonde. Decal Forward+/Mobile uniquement, Compatibility non qualifié ; couches de réception à isoler dans les scènes réelles. Rapports source U valeur/gradient albédo 1,084/0,958, normal 0,934/0,935, ORM 1,084/0,909. Reconstruction exacte vérifiée. Le rendu demeure procédural et les bords d'usure trop réguliers.

### M5 : terrain

Deux variantes sur les mêmes quatre chunks 8 × 8 m, soit 16 × 16 m : référence procédurale sans lecture texture, référence texturée PBR terre/roche/sable/herbe (12 lectures textureGrad au maximum fixe par fragment, 4 × albédo/normal/ORM). Poids pente/altitude/peinture normalisés, phase world XZ métrique continue, macro variation et humidité locale. 4356 sommets, 8192 triangles, 4225 positions uniques ; 131 échantillons partagés ont des erreurs position/normale/peinture/poids égales à zéro. XZ étire sur les fortes pentes ; triplanaire sélectif, LOD/streaming, collisions et végétation géométrique ne sont pas livrés. Les variantes sont isolées du gameplay et la variante PBR refuse toute carte originale manquante, sans fallback CC0. Macro coloration ne garantit pas l'absence de répétition visible.

### M6 : catalogue et qualification

Dix nouveaux candidats 1K : béton lisse/brut, asphalte, acier nu/oxydé, terre sèche, gravier, roche, sable et sol herbeux. Au total 13 texturés + 3 natifs, 19 IDs stables (bois, denim, caoutchouc en attente). Aucune modification des propriétés physiques/acoustiques. Toutes les nouvelles cartes passent le seuil provisoire de raccord 1,5, acier à la limite du gradient. La première terre sèche échouait (ratio ORM 1,75), recette de mottes continues corrigée et conforme. Les huit sorties déjà générées ont été reconstruites à l'identique après la correction avant actualisation de leur provenance ; les 13 masters reproduits octet pour octet. Sources 16 bits, ORM sémantique (acier nu métallique, corrosion mixte, autres diélectriques), import 1K ; 94 sidecars catalogue/références vérifiés, quatre imports architecture séparés. Pas de bibliothèque de production. Les cartes restent estimées procéduralement, la netteté réelle et le photoréalisme restent à améliorer, indépendamment de la direction artistique.

Nouvel accès depuis Material & Shader Lab : Architecture / Terrain, façade A/B et deux terrains sec/humide, six lumières, qualité, angle de caméra. Galerie locale .godot/material-gallery/catalogue-v2.html ouvre les PNG originaux en pleine résolution. Six captures réelles 640 × 360 Forward+ Vulkan logiciel (façade, terrain procédural, terrain PBR chacun A/B) et preuves hash/diff dans docs/material-evidence/architecture-terrain-software.json. Rendu inspecté, pas de benchmark RTX.

Qualification CLI : tests/material_qualification_probe.gd, SubViewport effectif 1920 × 1080, 120 frames chauffe, 300 échantillons ×3 par cas, ordre alterné, native/macro/POM/stochastique, façade et terrains, mesures GPU/CPU/frame et P50/P95/P99, mémoire moteur/draws/pipelines. Check-only validé ; headless refusé, logiciel seulement avec --allow-software. Pas de mesure matérielle exécutée : GPU partagé et laptop indisponible. Le premier intervalle est une transition de cas, pas une preuve de cache froid ; compteurs mémoire moteur et pas VRAM système. Le banc reste à exécuter sur RTX 3060/4070 isolées.
```sh
godot --path . --rendering-method forward_plus --script res://tests/material_qualification_probe.gd -- --output=res://.godot/material-qualification-rtx3060
```

Validation finale ciblée : 884 assertions sur neuf suites matériaux/architecture/terrain/galerie, 264 paramètres/physique/acoustique supplémentaires (1148 au total), 2 nouveaux tests Python catalogue, 13 reproductions exactes, 2 exports Linux client/serveur vérifiés hors source. Contrôle serveur : catalogue logique présent ; shaders, trims, terrain et textures absents ; références CC0 et sources exclues des deux packs. Pas de nouvelle régression globale ni réseau. L'issue #68 reste ouverte : couverture technique M0–M6, qualification du réalisme, direction artistique, performance, intégration de production et plateformes ouvertes. Aucun commit/push/merge du code.

## Catalogue complet et diagnostic du réalisme — 11 décembre 2026

Correction utilisateur préalable : le manque de netteté et de photoréalisme est un défaut de réalisme, pas de direction artistique. Les axes réalisme, technique et identité visuelle sont distincts.

### Derniers candidats techniques
Trois recettes originales indépendantes (final_material_recipes.py, build_final_materials.py) : chêne longitudinal 1,2 m / 1,5 mm d'amplitude ; denim diagonal approximatif (128 fils sur 10 cm, 0,55 mm de relief de référence), caoutchouc industriel moulé 2 m / 6 mm. Ni fibres réelles, ni anatomie du bois mesurée, ni scan. Les trois sont diélectriques et préservent les IDs, surfaces physiques et échelles existantes. 1K natif, hauteur 16 bits, normales métriques, ORM et profondeur cohérents. Les premiers chêne et denim ont échoué sur des raccords de normales et/ou ORM. Une translation cyclique commune de tous les canaux (coupe y/x 28/147 pour le chêne, 105/7 pour le denim à 1K) choisie après analyse des gradients, sans flou ni modification de pixels, réduit les sauts mesurés. Ce choix optimise la position du raccord ; il ne valide ni le réalisme ni l'absence visuelle de répétition. Seuil 1,5 inchangé. Ratios valeur/gradient finaux chêne 1,000/1,000, denim 1,000/1,019, caoutchouc 0,250/1,125. Les trois sorties reproduites à l'identique, caoutchouc inchangé après mise à jour des recettes sœurs. Catalogue : 16 originaux + 3 natifs, zéro pending, aucune promotion au statut qualifié. Les 13 masters précédents n'ont pas été réécrits.

### Diagnostic de netteté
Outil audit_material_detail.py : contrôle des empreintes des cartes, densité métrique, contrastes/gradients en luminance linéaire et pyramide simulée par réduction 2×2. Recadrages natifs 256×256 sans interpolation. Aucun score de réalisme, bruit et contours artificiels peuvent augmenter ces mesures. Pyramide diagnostique et non chaîne réelle des mipmaps Godot. Densité au niveau 1K : brique et pavés 640 texels/m (1,5625 mm/texel), enduit 512 (1,953 mm), terre 256 (3,906 mm), denim 10240 (0,0977 mm). Deux expériences albédo natif 2K, brique et enduit, calculées directement avec la même recette et le même seed, sans nouvelles fréquences ni upscale ; comparaison avec recadrage 1K agrandi 2× sur la même surface physique. Différence RMS luminance linéaire 0,00195 et 0,00437 respectivement. Inspection visuelle : contours un peu mieux définis, matière encore synthétique, détails photographiques absents. Aucune modification runtime des trois pilotes, les 2K sont des expériences albédo seulement.

Probe material_import_detail_probe.gd et compare_import_detail.py : lecture réelle des trois cartes de chacun des trois pilotes via Godot Forward+ Vulkan logiciel llvmpipe. Les neuf textures compressées sont lisibles, résolution 1024×1024, 10 mipmaps hors niveau de base. Comparaison mip principal décompressé, pas de filtrage caméra. RMSE albédo maximale par canal 1,40 sur 255 ; erreur RMS luminance linéaire brique/pavés/enduit 0,00116/0,00074/0,00139 ; p95 erreur angulaire des normales 3,46°/3,15°/1,27° (reconstruction Z depuis XY, pas de comparaison du canal B non stocké). La compression au niveau de base n'explique pas à elle seule l'aspect flou des trois masters. Le manque de détails sources est directement observable ; l'effet du filtrage, des mipmaps réelles à distance et de l'éclairage reste à isoler dans un rendu contrôlé. Pas de conclusion sur les autres matériaux ni RTX.

Preuves : docs/material-evidence/source-detail-report.json et import-detail-software.json ; galerie .godot/material-detail-proof/index.html, comparaison native-2k-comparison.jpg, catalogue complet .godot/material-gallery/catalogue-v3.html. Six suites Godot ciblées 539 assertions réussies (102 catalogue, 274 visuels, 47 lab, 25 vieillissement, 78 terrain, 13 galerie), huit tests Python (2 derniers matériaux, 2 catalogue étendu, 4 détail), 106 sidecars vérifiés ; deux packs Linux chargés hors projet, 19 IDs des deux côtés et 19 masters uniquement client. Aucune régression globale ni benchmark RTX. Aucun commit/push/merge du code. Les véritables sources photographiques et leur transfert restent ouverts, de même que qualification du réalisme, direction artistique, performances et intégration de production.

## Diagnostic du filtrage à l'écran — 11 décembre 2026

Nouvelle sonde tests/material_screen_detail_probe.gd : quad UV métrique 20 m, trois pilotes, viewport 640×360 à échelle 1, FOV vertical 50°, MSAA/TAA/AA écran désactivés, quatre positions (0,8/3/12 m de face et 3 m à 65°), albédo non éclairé avec import anisotrope, import trilinéaire, import sans mipmaps (diagnostic seulement), PNG non compressé avec mipmaps générées par ImageTexture. Même géométrie/caméra entre variantes. Trois éclairages PBR comparés à 0,8 m (direct, couvert, intérieur). Deux prises avec déplacement latéral 5 mm à 65° par matériau pour diagnostic de changement spatial, pas un score de scintillement. Aucune modification des réglages joueur, ni benchmark RTX. La référence PNG non compressée inclut une différence potentielle de construction des mipmaps ; la lecture mip principal précédente isole mieux la compression.

Premier lot interrompu à timeout 170 s, 40 captures réelles (21 brique, 19 pavés) ; manifeste rétrospectif reconstruit depuis le script exact et les lignes CAPTURE du log, empreintes sauvegardées. Il ne s'agit pas d'un manifeste émis par le moteur. Sonde améliorée : --material=<id> et --output=res://.godot/<nouveau dossier>, manifeste atomique avec hash après chaque capture, protection contre écrasement. Second lot enduit terminé 21/21 avec manifeste moteur. Total 61/63 captures, 46 comparaisons, toutes les comparaisons principales complètes ; deux déplacements pavés manquants. Comparateur compare_screen_detail.py contrôle dimensions, empreintes, matrice et statut partiel ; ROI centrale 256×144, luminance linéarisée et gradients. Les écarts ne sont pas un score de réalisme.

Résultats RMSE luminance linéaire par rapport au mode anisotrope : à 12 m, trilinéaire brique/pavés/enduit 0,00052/0,00109/0,00117, sans mipmaps 0,01670/0,02255/0,02097, PNG non compressé 0,00166/0,00159/0,00266. À 65° : trilinéaire 0,00673/0,01000/0,01773 ; sans mipmaps 0,01128/0,01439/0,01628 ; PNG 0,00129/0,00144/0,00169. Planche inspectée : le trilinéaire lisse plus visiblement les joints en angle rasant, la désactivation des mipmaps accentue des motifs aliasés, PNG et import anisotrope proches. Les sources restent synthétiques. Les comparaisons d'éclairage PBR démontrent un changement d'apparence, non une qualification de l'éclairage physique. Résultats à 640×360 sous Vulkan logiciel llvmpipe, pas de généralisation automatique à 1080p ou RTX. Conserver mipmaps et recommander anisotropie pour inspection oblique ; budget matériel à qualifier avant adoption globale.

Lab : nouvelle fenêtre d'inspection native des cartes chargées, défilement, zoom entier 1/2/4, filtre nearest, canal PBR et reconstruction Z normale. 1:1 en pixels logiques de l'interface (l'OS peut appliquer une mise à l'échelle HiDPI). Fermer/changer la carte libère la référence ; aucune copie. Nouveau filtre natif A/B local sur duplicatas (anisotrope par défaut, trilinéaire et sans mipmaps diagnostic), modes shader gardent leurs samplers fixes, choix exporté en JSON. Aucune carte ni master de production modifié. Tests : 16 inspector/filtre + 47 lab + 19 review + 25 weathering = 107 assertions réussies, 2 tests Python, 106 sidecars vérifiés, parse/import/UID OK. Pas de nouvel export pack ni régression globale dans cette passe.

Preuves : docs/material-evidence/screen-detail-brick-paving-software.json et screen-detail-plaster-software.json. Galeries .godot/material-screen-detail-proof/index.html, .godot/material-screen-detail-plaster/index.html, planche grazing-comparison.jpg dans le premier dossier. Le transfert des véritables sources photographiques reste non résolu (incoming vide). La prochaine priorité est de produire et intégrer les sources originales plus riches en microdétails réellement présents, sans bruit artificiel, upscale trompeur ou augmentation systématique de résolution. Réalisme, technique et direction artistique distincts. Aucun commit/push/merge du code.

## Sources originales plus détaillées et import groupé — 11 décembre 2026

Nouvelle source minérale générée originale 1254² (gen_id 7202d98a-ac09-4b92-989b-19155ad9168c), source photographique synthétique, pas scan ni albédo physiquement mesuré. Étendue provisoire déclarée 0,4 m (3135 texels/m source estimés), à confirmer selon grain réel souhaité. Les deux tentatives suivantes de génération de terre cuite ont produit des tableaux de bord inexacts ; ils sont rejetés, aucun de leurs chiffres ou visuels n'est une preuve. La terre cuite reste à générer. Paquet Ostravon_Sources_Originales_20261211.zip contient les deux PNG originaux non modifiés pierre/enduit et bundle.json (empreintes, dimensions, provenance et droits à vérifier), aucun code. Archive SHA256 c0a3ff98f33910328cfe50ea9525253d034e7d36aab6128470659f3fe7454b45, 8247105 octets. Vérification des deux PNG et CRC dans environnement ChatGPT. Pas d'upload extérieur.

Outil import_original_sources.py : archive allowlist stricte, SHA, bornes tailles/dimensions, absence de liens et scripts, préparation avec les recettes locales existantes, validation indépendante et staging atomique de chaque révision acceptée, pas de réécriture ni promotion, nouvelle tentative identique idempotente. Couleur et microrelief structurés sont distincts et les refus explicites. Par défaut dry-run, --stage nécessaire pour écrire les candidats. Tests synthétiques 3/3 (pipeline complet pierre/enduit, réimport identique, chemins/scripts/hash invalides, dry-run). 63 assertions Godot de régression de revue (19+22+22) sur fixtures existantes. Les masters pilotes vérifiés inchangés.

Reconstruction diagnostique séparée dans l'environnement ChatGPT à partir de la recette cobble_v2 du worktree : cinq cartes canoniques (normal, ORM, depth, mask, height16) ont des pixels strictement identiques aux empreintes relevées sur la machine, albédo canonique local non identique ; donc le comparatif utilise une référence reconstruite, pas la copie exacte du master. Composition réelle de la nouvelle source : albédo 1K, max ratio valeur/gradient 1,028/1,020, joints purs identiques à cette référence locale. Microrelief normal estimé ±0,45 mm, max mesuré 0,449897 mm, ratios normales 0,769/0,611 ; normales hors faces solides inchangées. Nouveau calcul albédo 2K natif à partir de la même source, même échelle 1,6 m, max raccord valeur/gradient 1,026/1,040 ; détails plus visibles sur fenêtre physique 40 cm. Pas d'upscale ni sharpen pour le 2K, aucune garantie de géométrie 2K pixel-identique au worktree 1K. Le 2K demeure un essai d'albédo uniquement, pas de contrat runtime. Preuve docs/material-evidence/generated-stone-local-diagnostic.json ; aperçus livrés dans la conversation. Aucun rendu Godot de ces vrais candidats, aucun benchmark RTX.

Transfert save_image réessayé mais association chat/extension toujours en échec. Archive réelle non présente dans le worktree ; seule action manuelle restante pour ce paquet : la placer localement, par exemple dans Téléchargements. Depuis prototypes/fps-sandbox :
```sh
~/ComfyUI-Installs/ComfyUI/standalone-env/bin/python tools/materials/import_original_sources.py ~/Téléchargements/Ostravon_Sources_Originales_20261211.zip --stage
```
Puis actualiser les candidats de pavés/enduit dans le lab. Tous les contrôles s'exécutent localement avant staging. Le code est sur feat/material-shader-foundation sans commit/push/merge. Le gain de netteté est une amélioration du réalisme de la source, pas une validation complète du photoréalisme ; relief mesuré, éclairage, performance et DA restent distincts.

## Résolutions natives structurées 2K et 4K — 12 décembre 2026

Branche matériaux synchronisée avec dev 0bca9a3 via merge 54d45b4, checkpoint ae99061 déjà publié. Cette tranche est indépendante de la qualification de réalisme. Les sources générées réelles n'ont toujours pas été transférées ; les essais utilisent exclusivement des fixtures synthétiques déclarées.

### 2K : contrat de revue
prepare_native_structured.py, schéma 3, contract native-structured-2k-v1 : échantillonnage direct de la source à 1280 texels/m et réévaluation de la géométrie analytique canonique (brique/pavé) sur la grille 2048². Six cartes recalculées, pas un upscale de 1K, ni une promesse de géométrie pixel-identique entre résolutions. Les cartes de données restent procédurales, sans microrelief estimé supplémentaire. Même échelle 1,6 m, amplitudes de référence 12/18 mm, ORM diélectrique, profondeur inversée une fois. Source carrée RGB PNG non taguée ; densité déclarée >=1280 texels/m ; extent estimé 0,4–1,6 m. Contrat et empreintes des dépendances, reconstruction indépendante via validate, seuil de raccord inchangé. Les révisions 1K générées et micro restent compatibles.
```sh
python tools/materials/prepare_native_structured.py prepare cobble_stone stone.png /tmp/stone-2k --origin "source originale; identifiant" --rights "droits à vérifier" --swatch-m 0.4 --confirm-original
python tools/materials/prepare_native_structured.py validate /tmp/stone-2k
python tools/materials/prepare_native_structured.py stage /tmp/stone-2k
python tools/materials/import_original_sources.py sources.zip --native-2k
python tools/materials/import_original_sources.py sources.zip --native-2k --stage
```
Le bundle peut préparer couleur/micro/2K pour les deux structurés ; enduit toujours contrat 1K. La voie 2K est opt-in, source insuffisante refusée. Dry-run synthétique testé sur les trois révisions pavés, aucune écriture de candidats réels. Dossier native2k_<hash12> détecté par le lab. Le loader éditeur contrôle contrat, SHA fichiers, base canonique et taille réelle mais ne réexécute pas la recette Python : il faut impérativement utiliser la validation/staging hors ligne de sources fiables. Quatre ImageTexture non compressées, mipmaps, même UV et profondeur 2K pour POM, titre et export JSON indiquant résolution, inspecteur 1:1, retour 1K sans mutation. Test de charge 26 assertions + 148 assertions de régression (trois probes structurées 22 chacune, enduit 19, lab 47, inspecteur 16). Six captures Godot 320×240, master 1K / candidat 2K / candidat 2K POM pour deux IDs, Vulkan logiciel. Comparatif de fonctionnement, pas A/B résolution seule puisque les couleurs sources diffèrent. Aucune mesure GPU RTX.
```sh
godot --headless --path . --script res://tests/material_native_detail_probe.gd -- /tmp/native-candidates
godot --path . --rendering-method forward_plus --script res://tests/material_native_detail_render_probe.gd -- /tmp/native-candidates
```
Le dossier des probes contient brick_red et cobble_stone, chacun avec une seule révision native2k_<hash12> validée. Les 2K testés passent les seuils de raccord, max albedo valeur/gradient 0,763/0,714 brique et 1,000/1,024 pavé. Les 1K restent actifs en production.

### 4K : génération hors moteur uniquement
prepare_native_4k.py : 4096² à 2560 texels/m (0,390625 mm/texel), même géométrie analytique, échantillonnage source dense, bandes de 64 lignes, normales avec halo périodique et dérivées métriques. Histogrammes entiers pour percentile des sauts/gradients (équivalence numérique testée), pas de gros tableaux temporaires float64. Source insuffisante refusée. Six cartes et manifeste de provenance, contrat native-structured-4k-offline-v1, état offline_candidate. Deux générations complètes pavé synthétique 1200²/0,4 m identiques octet pour octet (y compris manifeste). 39,78 et 40,78 s CPU wall, RSS max 369672/369844 KiB, environ 361 Mio, aucun swap mesuré dans le processus. Taille du dossier 83 103 977 octets (source incluse). Seuil 1,5 : albedo 1,061/1,098 ; normal 0,750/0,571 ; depth 0/0,5 ; ORM 0/1. Deux tests Python 2K, trois 4K, 174 assertions Godot ciblées. Pas de validation complète brique 4K, pas de loader ni staging 4K, aucune intégration runtime ou mesure VRAM. La densité déclarée ne garantit pas la richesse réelle des détails. Le 4K ne sera pas un réglage général automatique.
```sh
python tools/materials/prepare_native_4k.py cobble_stone stone.png /tmp/stone-4k --origin "source originale; identifiant" --rights "droits à vérifier" --swatch-m 0.4 --confirm-original
```
Preuves docs/material-evidence/native-detail-2k-4k.json, captures locales .godot/native-detail-render-proof. Aucune qualification de réalisme : transfert des véritables sources, argile, microgéométrie crédible, intégration 4K contrôlée et qualification RTX ouvertes. Les tests de fusion précédents 39 Python et 1230 assertions ne constituent pas une régression globale de cette extension. Aucun remplacement du master ni modification de dev/main.

## Diversification géométrique structurée — 12 décembre 2026

Nouvelle recette indépendante `structured_relief.py`, étude procédurale sans image externe ni scan. Grille running bond maintenue (100 pavés de module 160×160 mm, 160 briques de module 200×80 mm sur 1,6 m), attributs déterministes par élément, petites translations, rotations, variations de dimensions et rayon d'angle, fractures elliptiques soustractives, chanfreins, élévations, inclinaisons, bombement et pores. Une même distance analytique pilote le masque, la hauteur, la couleur et l'ORM. Normales métriques dérivées de la hauteur quantifiée 16 bits, profondeur inversée. Corridor de cellule de 10 mm avant transition de 1,2 mm par côté, noyau protégé minimal 7,6 mm ; pas de chevauchement ni suppression d'une ligne de joints. Premier essai brique rejeté (gradient horizontal normale 2,15) ; corridor élargi sans modifier le seuil 1,5. Deux candidats 1K reconstruits et vérifiés intégralement, max ratio valeur/gradient albédo brique 0,40/1,167 et pavé 0,20/0,571 ; normales 0,429/0,316 et 0,667/0,484. Périodicité sur coordonnées signées, invariance de partition, PBR cohérent (trois tests Python).

Mesures à 1K : aire apparente pondérée des faces pavé 177,39–208,83 cm², brique 107,02–130,23 cm² ; hauteur au centre des cellules pavé 12,20–15,92 mm, brique 8,05–10,83 mm par rapport à la référence zéro de la carte (pas des mesures de pierres réelles). L'étude est une représentation de relief 2,5D, pas une modification des meshes, collisions ou silhouettes. Le paramètre strength=0 n'est pas le master précédent. 2K autorisé par le constructeur mais seuls les candidats 1K ont été intégralement générés et validés ici.

```sh
python tools/materials/build_structured_relief.py build cobble_stone /tmp/paving-relief
python tools/materials/build_structured_relief.py validate /tmp/paving-relief
python tools/materials/build_structured_relief.py stage /tmp/paving-relief
```

Remplacer l'ID par brick_red pour l'autre famille. Staging local sans écrasement sous source/candidates/<id>/relief_<hash12 du manifeste>. Sources incoming et candidats désormais ignorés par Git ; partager les recettes et preuves, pas les caches. Loader éditeur vérifie identité, SHA des fichiers, empreintes des recettes principales et base canonique, taille PNG ; validation Python indépendante obligatoire, le loader ne reproduit pas les cartes. A/B avec master, POM lié à depth de la révision, export JSON du hash du manifeste (aucune fausse provenance photo). Deux candidats effectivement stagés localement. 174 assertions Godot ciblées (22 nouvelles), huit captures comparatives 320×240 Forward+ logiciel, natives et POM avec paramètres identiques entre master et candidat, différences mesurées. Le changement de recette affecte aussi l'albédo : ce n'est pas une ablation du seul relief. Visuellement les éléments sont plus variables, mais l'aspect reste procédural ; aucun photoréalisme validé. Preuve docs/material-evidence/structured-relief-software.json, planche locale .godot/structured-relief-render-proof/comparison.jpg. Aucun remplacement de master ni benchmark RTX. Sources détaillées et 4K revue moteur toujours à traiter.

## Relief hybride géométrie / POM / normales — 12 décembre 2026

Prototype local au lab, une seule tuile 1,6 × 1,6 m. HybridReliefPatch construit un ArrayMesh depuis les pixels de profondeur 8 bits vérifiés du candidat relief (même image décodée, pas de réouverture non vérifiée). Échantillonnage bilinéaire périodique aux centres de texels, déplacement métrique négatif depuis le plan supérieur, UV identiques au PlaneMesh. Normales et tangentes du maillage dans le repère plan volontairement : la normal map intégrale porte les pentes et les microdétails une seule fois ; le maillage porte les silhouettes et les ombres géométriques. Pas de POM sur le maillage déplacé. AO précalculée conservée, son cumul avec les ombres reste à évaluer. Géométrie visuelle 2,5D, pas de volumes de pierres séparés, pas de collisions ni de changements de gameplay.

Modes automatiques : géométrie à <=1,4 m, sortie à >=1,8 m ; POM intermédiaire (fondu existant 6–12 m), normales seules à >=12,5 m, retour POM à <=11,5 m. Distance mesurée au centre de la tuile. Hystérésis, mais changement de mesh instantané sans fondu ; aucune garantie de continuité temporelle ni de raccord entre tuiles de LOD différents. Deux densités 128 et 256, respectivement 16641/66049 sommets et 32768/131072 triangles ; plan 2 triangles. Maillage généré et conservé en mémoire même quand masqué. Grille 128 par défaut dans la galerie ; aucune sélection globale de production ni streaming.

Mesures sur 262144 points par configuration, écart d'interpolation triangulaire par rapport à la profondeur échantillonnée :
- brique 128 : RMS 1,18158 mm, max 7,48529 mm ; 256 : RMS 0,59407 mm, max 4,29706 mm.
- pavé 128 : RMS 1,26688 mm, max 7,97427 mm ; 256 : RMS 0,61005 mm, max 4,67647 mm.
- bords périodiques identiques dans chaque densité ; repère tangent vérifié avec tolérance de quantification Godot 0,00003. Erreurs maximales encore importantes aux joints. Aucun seuil de précision de production ratifié.

UI éditeur bouton Relief hybride : A POM et B hybride avec mêmes cartes, caméra, lumière, UV et variation macro désactivée. Choix du candidat local, densité, distance, angle, six éclairages, mode forcé ou auto. Absence de candidat gérée sans substitution. Les six captures 640×360 sont faites à 1,1 m/20° avec les mêmes cartes dans les trois modes, Forward+ logiciel llvmpipe. Les silhouettes varient effectivement avec le mesh ; réalisme des matières toujours insuffisant. Pas de benchmark GPU. Preuves docs/material-evidence/hybrid-relief-software.json, planche locale .godot/hybrid-relief-render-proof/comparison.jpg.

Tests : 71 assertions géométrie/LOD, 11 galerie, 143 régression ciblée (225), plus 14 fixture synthétique indépendante enregistrée dans scenarios.txt (239 au total), 106 sidecars vérifiés. Probes d'intégration nécessitent les études relief stagées localement (voir section précédente) ; CI mesh autonome sans fichiers locaux :
```sh
godot --headless --path . --script res://tests/material_hybrid_mesh_test.gd
godot --headless --path . --script res://tests/material_hybrid_relief_probe.gd
godot --headless --path . --script res://tests/material_hybrid_gallery_probe.gd
godot --path . --rendering-method forward_plus --script res://tests/material_hybrid_render_probe.gd
```
Ne pas déployer cette grille uniforme sur une grande surface : priorité à une topologie adaptative concentrée sur les joints et chanfreins, budget par surface visible, puis transitions et raccords de LOD, mesures RTX. Aucun export pack ni régression globale dans cette passe, masters intacts.

## Topologie adaptative du relief hybride — 12 décembre 2026

Nouveau profil opt-in de la galerie Relief hybride : Adaptatif 256 (1,2 mm), les profils uniformes 128/256 et le défaut 128 restent inchangés. AdaptiveReliefMesh utilise une lattice 256, un quadtree déterministe et un critère d'écart de hauteur sur les sommets de cette lattice par rapport aux deux triangles d'un carré candidat. Les feuilles partagent tous les sommets de bord nécessaires (y compris les subdivisions des voisines) ; triangulation en éventail autour d'un centre échantillonné lorsque nécessaire. Bord extérieur verrouillé aux 1024 segments du profil uniforme 256. Bords compatibles entre tuiles de même phase à densité 256 ou adaptative, pas avec les tuiles planes ou uniformes 128 sans traitement supplémentaire. UV et repère tangent plan identiques ; aucun changement de shader, de collision ou de master. Entrée profondeur L8 1024²/2048², relief <=25 mm, tolérance 0,1–3 mm, budget max 131072 triangles, rejet si construction invalide. La tolérance est un critère local de simplification, pas une borne garantie de l'erreur sur la texture native : les centres et les triangulations de raccord sont évalués indépendamment, et les fréquences sous la lattice restent non résolues.

Mesures sur les deux études 1K existantes (262144 points par cas, rasterisation des triangles et comparaison à la profondeur bilinéaire). Brique uniforme 256 RMS 0,59407 mm ; adaptatif 0,3/0,6/1,2 mm : 107046/92546/84716 triangles, RMS 0,59538/0,59792/0,60307 mm. Pavé uniforme 256 RMS 0,61005 mm ; adaptatif : 119434/84250/75720 triangles, RMS 0,61073/0,61843/0,62600 mm. Profil 1,2 : -35,37 % et -42,23 % de triangles, 42871 et 38373 sommets. Maximum observé inchangé (4,297 et 4,676 mm). Chaque cas a zéro point non couvert, zéro anomalie de comptage d'arête ou de winding, 1024 arêtes externes, chevauchement sur frontières partagées avec écart <1e-6 m. Une tuile uniforme plate se réduit à 1024 triangles à cause du bord verrouillé. Génération CPU ponctuelle 204–300 ms sur les six cas, non benchmark de jeu, pas de construction par frame. Les meshes restent en mémoire, pas de streaming ni de budget multi-tuile.

Quatre captures comparatives 640×360 en Forward+ logiciel llvmpipe, même caméra 1,1 m/20° et mêmes cartes/matériaux. Écarts moyens absolus RGB sur l'image entière brique 0,0925/0,0624/0,0524 et pavé 0,0804/0,0747/0,0658 sur 255 ; pas de métrique perceptuelle, d'analyse temporelle ni de qualification du réalisme. Planche .godot/adaptive-relief-render-proof/comparison.jpg. Preuve docs/material-evidence/adaptive-relief-software.json. 97 assertions ciblées (13 probe réel, 11 nouveau test CI autonome, 14 ancien mesh, 12 galerie, 47 lab), 106 sidecars vérifiés. Les sources 2K admises par le constructeur n'ont pas fait l'objet de ces mesures. Aucun export, régression globale ni benchmark RTX pour cette passe.

```sh
godot --headless --path . --script res://tests/material_adaptive_mesh_test.gd
godot --headless --path . --script res://tests/material_adaptive_relief_probe.gd
godot --path . --rendering-method forward_plus --script res://tests/material_adaptive_render_probe.gd
```
Le premier test ne dépend pas des candidats locaux ; les deux probes nécessitent les études relief stagées, et un dossier de capture neuf. La réduction mesurée reste insuffisante pour généraliser la microgéométrie aux grandes surfaces. Prochaine tranche : continuité temporelle géométrie/POM, raccord des LOD entre tuiles, gestion de la présence et du cache des meshes, budgets et mesure RTX. Aucun seuil de production ni réalisme ratifié.

## Transition progressive du relief hybride — 12 décembre 2026

Mode opt-in « Auto progressif » dans la galerie ; ancien mode à seuils et modes forcés inchangés. Nouveau shader expérimental local hybrid_progressive.gdshader, dérivé de la sonde POM existante, sans modification du shader de production. Pour chaque sommet, calcul du poids de géométrie 1-smoothstep(1,4 m,2,2 m,distance caméra au plan supérieur en coordonnées monde). Déplacement local Y multiplié par ce poids, POM résiduel multiplié par 1-poids interpolé, normal map intégrale et repère tangent plan conservés. Une représentation opaque à la fois, pas de fondu alpha, pas de double rendu. POM résiduel approximatif : il n'est pas une intersection exacte avec la géométrie morphée et ne garantit pas la conservation de tout relief apparent en angle rasant. Le shader reprend aussi le fondu POM 6–12 m et les garde-fous angle/empreinte existants. Caméra explicite commune aux tuiles pour que les passes d'ombres ne modifient pas le champ de morphing. Pas de modification des collisions, masters ou paramètres globaux. Le shader local duplique actuellement le noyau POM ; mutualisation à envisager après qualification, pas de divergence production intentionnelle.

La décision CPU de remplacer le mesh par un plan utilise la distance minimale à la tuile supérieure, pas à son centre : projection sur axes orthogonaux (sol/mur/rotation/échelle), borne inférieure conservative si base cisaillée. Dès que la totalité de la tuile est hors de la bande, poids géométrique nul, même ShaderMaterial sur mesh et plan. Plus de transition native/custom à cet endroit. Deux triangles au loin, POM résiduel progressivement nul ; le shader reste actif, aucun gain GPU chiffré. La géométrie reste résidente en mémoire et le profil progressif peut conserver davantage de tuiles géométriques près de la caméra que l'ancien seuil central. Aucune gestion multi-tuile globale, cache ou streaming. Les tuiles compatibles partagent phase, profondeur, orientation et subdivisions de bord 256 (uniforme 256/adaptatif). Le profil uniforme 128 n'a pas le même échantillonnage de bord : pas de garantie de raccord mixte 128/256. Pour des tuiles planes adjacentes, le poids est nul sur leur bord partagé si leur remplacement CPU est autorisé.

Tests : 10 assertions CI autonomes (poids monotone, endpoints, bornes de distance), 20 intégration réelle sur 2 familles, 15 galerie, 14 grille, 11 adaptatif, 47 lab = 117 ciblées. Sur les deux paires 256/adaptatif, 257 sommets de bord, quatre positions de caméra, état mixte effectivement atteint : erreur de position monde CPU maximale 0 m, bord du côté plan à déplacement nul. Le test CPU reproduit le champ shader ; il ne constitue pas un readback des sommets GPU. Dix captures Forward+ logiciel 480×270, AA/TAA désactivés, échelle 1, caméras à 1,2/1,8/2,2 m normales au sol/mur avec décalage tangent, plus état mixte et comparaison du mesh aplati forcé au plan à caméra identique. Écarts moyens absolus RGB à la bascule 2,2 m : brique 0,00877/0,01421/0,01958 ; pavé 0,00488/0,00470/0,00530 sur 255. Deux pixels de silhouette brique dépassent 8 niveaux (max 99), aucun pavé (max 2). Ne pas déclarer une transition parfaite : rasterisation aux silhouettes, interpolation du poids, POM et ombres en mouvement restent à qualifier. Aucune mesure temporelle vidéo ni benchmark RTX. Preuve docs/material-evidence/progressive-relief-software.json, planche locale .godot/progressive-relief-render-proof/comparison.jpg. 106 sidecars vérifiés ; pas de régression globale ni nouvel export pack.

```sh
godot --headless --path . --script res://tests/material_progressive_relief_test.gd
godot --headless --path . --script res://tests/material_progressive_relief_probe.gd
godot --path . --rendering-method forward_plus --script res://tests/material_progressive_render_probe.gd
```

Le test autonome est inscrit au CI ; les probes exigent les deux études relief stagées et un dossier de rendu neuf. Prochaine tranche : gestion d'un budget visible multi-tuiles, cache partagé des meshes et libération contrôlée hors proximité, puis mesures RTX et évaluation temporelle. Les sources détaillées et le réalisme restent non qualifiés.

## Budget multi-tuiles et cache partagé du relief — 12 décembre 2026

Prototype éditeur « Budget multi-tuiles » accessible depuis la galerie Relief hybride. Grille bornée à 8×8, démonstration 6×6 (92,16 m²), une seule révision et phase périodique, profil adaptatif ou uniforme 256. Même ressource ArrayMesh pour toutes les tuiles géométriques de ce champ, même plan et matériaux partagés ; la géométrie des tuiles planes est détachée. Le shader progressif reçoit une caméra et un rayon communs, une seule mise à jour des paramètres partagés par appel ; les instances ne changent de mesh/visibilité que lorsque nécessaire. Aucun changement de collision ou de master.

Budget conservatif de triangles soumis, sans déduire le frustum ni les passes d'ombres : 2 triangles de base par tuile, supplément T-2 par mesh admis. Nombre de places = floor((budget-2N)/(T-2)). Rayon maximal=min(2,2 m, distance minimale au plan fini de la première tuile excédentaire, distances triées). Admission strictement inférieure au rayon ; les égalités sont exclues ensemble pour conserver le champ continu. Rayon proche proportionnel (1,4/2,2 du rayon lointain). Si budget sans places ou aucun mesh disponible, poids géométrique nul. Rayon croissant limité à 4 m/s, décroissance immédiate pour tenir le plafond strict ; téléportation, baisse de budget et égalités peuvent donc faire disparaître rapidement le relief. Pas de garantie temporelle parfaite. Une égalité à quatre tuiles et trois places peut rendre les quatre planes. Aucun arbitraire par ID ni raccord 128/256.

Cache de 2 entrées, plafond d'estimation payload 16 Mio, réservation conservatrice avant construction, clé famille/empreinte manifeste/profil/version mesh. Compteurs de leases ; aucune éviction d'entrée louée, LRU des entrées inactives. Champ relâche le lease lorsque plus aucune tuile n'a de mesh ; cache tiède réutilisé, purge inactifs explicite ou éviction à pression. Mémoire estimée 64 octets/sommet +4 octets/index, pas une mesure RAM/VRAM, ni budget textures, matériaux, nœuds, pilote ou copies externes. La reconstruction après purge est synchrone et peut bloquer ; vrai streaming, préchauffage et libération temporelle restent ouverts. La galerie permet de déplacer la caméra, changer profil/matériau/plafond et vider cache inactif.

Mesures : 121 positions de caméra pavés sur 36 tuiles, budget 300000, maximum 3 tuiles détaillées / 227226 triangles (contre 2725920 pour toutes détaillées, comparaison de triangles soumis pas FPS). 61710 échantillons de champ sur bords horizontaux partagés, écart maximal pondéré par amplitude <2e-9 m, aucune tuile plane avec poids non nul sur ces bords. Une construction, cache 3364512 octets estimés (3,21 Mio). Après sortie : zéro lease actif ; purge puis reconstruction vérifiées. Deux révisions indépendantes et refus d'éviction louée testés. 1000 configurations aléatoires déterministes du budget en CI autonome. 154 assertions ciblées (7 politique, 21 intégration, 9 galerie, 117 régression), 106 sidecars.

Six captures 640×360 Forward+ logiciel llvmpipe : pavé 227226 et brique 254214 triangles à budget 300000, trois tuiles chacune ; 72 triangles au budget minimal ou à caméra éloignée. Rayon effectif rapproché 1,07819 m pour les deux. Deux révisions cache 7124848 octets estimés. Écart moyen RGB budget vs plans à caméra identique <=0,027/255 par canal ; effet très faible dans ces vues, le rayon serré réduit fortement l'intérêt visuel. Ne pas conclure à un gain de réalisme ni à une économie GPU : géométrie et POM résiduel peuvent coexister, le cache ne réduit pas la quantité de triangles rendus. Budget 300000 uniquement expérimental, à déterminer après qualification. Preuve docs/material-evidence/relief-budget-software.json, planche locale .godot/relief-budget-render-proof/comparison.jpg. Aucun nouvel export, régression globale ni benchmark RTX.

```sh
godot --headless --path . --script res://tests/material_relief_budget_test.gd
godot --headless --path . --script res://tests/material_relief_budget_probe.gd
godot --headless --path . --script res://tests/material_relief_budget_gallery_probe.gd
godot --path . --rendering-method forward_plus --script res://tests/material_relief_budget_render_probe.gd
```

Le test politique est autonome ; probes nécessitent études relief stagées, dossier de rendu neuf. Prochaine priorité : évaluer en mouvement le gain visible par rapport au POM seul, réduire fortement le coût de la topologie, ajouter préchargement/cache à coût borné et mesurer RTX avant généralisation. Sources photoréalistes toujours non intégrées.

## Qualification comparative RTX du relief — 12 décembre 2026

Sonde matérielle `material_relief_motion_probe.gd` : champ de 36 tuiles (92,16 m²), mêmes études de relief 1K, même shader progressif, cartes, éclairage, FOV 65°, parcours fermé de caméra à poses indexées (pas de vitesse temps réel garantie), pas de collision. Trois plafonds de triangles soumis : 72 (plans + POM, géométrie désactivée), 300000 et 1000000. Profil adaptatif. Résolution effective 1920×1080, Forward+ Vulkan sur RTX 3060 12 Go, AA/TAA désactivés, VSync désactivée, max FPS non limité, delta politique fixé à 1/60 s. 120 images de chauffe, 300 mesurées × 3 répétitions × 3 budgets × 2 matériaux, ordre alterné. 5400 mesures ; les captures sont séparées (72 images 1080p, 12 poses par cas, mêmes états du budget que pendant la mesure). La première exécution complète a signalé un avertissement d'interpolation physique de caméra ; exclue des résultats retenus. Deuxième exécution avec interpolation désactivée localement pour caméra et champ, sans avertissement. Pas de modification des paramètres enregistrés. La machine n'était pas entièrement isolée : applications de bureau résidentes, GPU à 2 % avant mesure et ~3,2 Go VRAM déjà occupés, aucun autre Godot/Blender observé au lancement. Ne pas extrapoler aux FPS du jeu complet ou à une 4070 Laptop.

| Matériau | Budget | GPU P50/P95/P99 (ms) | CPU viewport P95 (ms) | Intervalle frame P95 (ms) |
|---|---:|---|---:|---:|
| Pavés | 72 | 1,585 / 1,783 / 1,905 | 0,311 | 1,977 |
| Pavés | 300000 | 2,286 / 2,507 / 2,624 | 0,359 | 2,601 |
| Pavés | 1000000 | 3,590 / 4,138 / 4,284 | 0,413 | 4,215 |
| Briques | 72 | 1,598 / 1,809 / 1,947 | 0,255 | 1,925 |
| Briques | 300000 | 2,127 / 2,381 / 2,517 | 0,294 | 2,484 |
| Briques | 1000000 | 2,969 / 3,324 / 3,433 | 0,312 | 3,416 |

Percentiles sur les 900 mesures valides de chaque configuration ; horodatages GPU/CPU du moteur, intervalle post-draw incluant politique/présentation, compteurs pouvant être décalés. Aucun score FPS du jeu. P95 300000 vs 72 : +0,724 ms pavés et +0,572 ms briques ; 1000000 : +2,355 et +1,515 ms. Le budget 300000 active de la géométrie dans 99,33 % des poses, mais la différence visuelle reste minime : maximum des moyennes absolues RGB sur image entière 0,0283/255 (pavés), 0,0525/255 (briques) ; dans le centre fixe 960×540, 0,00563 et 0,01030. Max fraction de pixels avec au moins un canal différant de plus de 8 niveaux : 0,0423 % et 0,1528 %. À 1M : moyennes maximales 0,672 et 1,262, fractions max 2,133 % et 5,899 %. Différence de rendu, pas mesure de réalisme ; le budget 1M montre davantage de relief mais son coût n'est pas justifié pour un champ général dans ces essais.

Sonde dense `material_relief_crossing_probe.gd` : 61 poses à 640×360 sur traversée latérale de -0,5 à +0,5 m à hauteur 0,65 m, budgets 72 et 300000, deux matériaux, 244 captures. À la pose 30, égalité de quatre tuiles : 72 triangles, zéro géométrie et pixels identiques au POM seul pour les deux. Sur les 61 poses, différence moyenne RGB max 0,01552 pavés / 0,01958 briques. Variation maximale moyenne du résidu écran hybride-POM entre poses consécutives 0,02443 / 0,03128 niveaux ; pixels dont au moins un canal du résidu varie de plus de 8 : max 0,02865 % / 0,01693 %. C'est un diagnostic en coordonnées écran à poses fixes, pas un score de scintillement compensé par mouvement ni une vidéo temps réel. Les téléportations, changements brusques de budget, autres éclairages et angles extrêmes restent ouverts.

Décision technique provisoire issue de ces mesures : conserver POM seul comme référence de déploiement à qualifier, ne pas promouvoir le relief hybride sur les surfaces répétées générales. Réserver la géométrie aux cas où une silhouette ou un relief proche apporte un bénéfice démontré ; conserver le prototype et ses tests dans le lab. Pas de modification de master, des shaders de production ou des réglages joueur. Prioriser sources originales riches et PBR, anti-répétition et qualification des matériaux en conditions représentatives plutôt que poursuivre une optimisation géométrique sans bénéfice visible. Le réalisme reste indépendant de la direction artistique et non validé, sources réelles toujours non transférées. Ne pas assimiler les faibles différences de pixels à une preuve d'égalité perceptuelle universelle. Streaming asynchrone du prototype différé tant que son intérêt n'est pas établi.

Reproduction (nouveaux dossiers de capture, backend matériel RTX ; candidats relief locaux stagés) :

```sh
godot --path . --rendering-method forward_plus --script res://tests/material_relief_motion_probe.gd -- --output=res://.godot/relief-motion-new
python tools/materials/compare_relief_motion.py .godot/relief-motion-new /tmp/relief-motion-summary.json
godot --path . --rendering-method forward_plus --script res://tests/material_relief_crossing_probe.gd
python tools/materials/compare_relief_motion.py .godot/relief-crossing-rtx /tmp/relief-crossing-summary.json --crossing
python tools/materials/test_relief_motion_comparison.py
```

La sonde de mouvement accepte aussi --short (smoke uniquement : 30 chauffe, 60 mesures, une répétition). La sonde de croisement refuse un dossier existant : archiver la preuve précédente avant de relancer. Le comparateur vérifie matrice des cas, budgets, empreintes des captures, tailles, mêmes poses et cohérence des états capturés/mesurés. Résultats : docs/material-evidence/relief-motion-rtx3060.json et relief-crossing-rtx3060.json ; données brutes JSON gzip correspondantes avec empreintes des images et mesures par image, décompression bit à bit vérifiée. Captures originales locales .godot/relief-motion-rtx3060-fixed-camera et .godot/relief-crossing-rtx, planche comparison.jpg dans le premier. 154 assertions Godot de régression ciblées, 2 tests Python, 106 imports vérifiés. Pas de nouvel export pack ni régression globale ; 4070 Laptop, autres plateformes et scènes complètes restent à mesurer.

## Sources RGB originales et relief diversifié — 12 décembre 2026

Les trois sources générées sont disponibles dans le fichier de conversation Ostravon_Sources_Originales_20261212.zip (12 231 977 octets, SHA256 17096e6ffd2cf1eee45b532ab1d0f6690ddccd2b48714b9cabfcc19d8a68d46f). PNG RGB carrés non tagués, 1254², originaux préservés octet pour octet ; aucun fichier de source n'est encore arrivé dans le worktree Linux. Pas de bibliothèque de textures externe. Les droits de distribution restent à vérifier, pas de promotion de master.

| ID | Identifiant génération | SHA256 source |
|---|---|---|
| cobble_stone | 7202d98a-ac09-4b92-989b-19155ad9168c | 231d7017a72aec32e6f9c9c6d41ca7a93b311243faf4136c58001c83dfac3446 |
| plaster_aged | 296f1238-4f14-41c2-b55a-f6144cdd0b22 | 539e0518ac8dc3a98b704adb8a27cbda25c1a326ed396a3f068eb08ef4d83c61 |
| brick_red | 481b6578-c46c-46be-bf32-f68470d3e4b9 | fca9b733a7c18de20187e753cd9c494b5e5a5e85efcfb2e30214c263066bee1b |

Le lot contient un manifeste et trois sources, CRC et SHA vérifiés dans l'environnement de conversation ; les sources pierre/argile déclarent un extent estimé de 0,4 m (3135 texels/m déclarés, pas une mesure de résolution optique). La planche Ostravon_Comparatif_RGB_Relief_2K.jpg (SHA256 94aaf773b6cec8babd1898b64b2858c51817f36d6294d22ee1a94de1800575fa) montre une prévisualisation CPU 2048² calculée dans l'environnement de conversation avec une transcription locale du calcul analytique et de l'échantillonnage, pas le script épinglé exécuté sur le poste, ni un rendu moteur. Max ratios albédo valeur/gradient dans cette prévisualisation : pavés 1,026/1,019, briques 0,737/0,704 ; tous ratios des quatre cartes <=1,5. Ne pas traiter ces valeurs comme validation de la révision de production. Grain chromatique amélioré visuellement, éclairage, microrelief, réponse physique et réalisme non qualifiés.

Nouveau contrat structured-relief-rgb-v1 (prepare_relief_source.py) : recalcule la recette analytique diversifiée à 1024 ou 2048, échantillonne les sources RGB par élément avec la grille non déformée de cette recette, rotations 90° pierre et 180° argile, variation tonale déterministe, préfiltrage à la densité de sortie et mélange en couleur linéaire. Les pixels de mortier/masque <=127 restent strictement identiques ; les cinq cartes de données (normal/ORM/depth/height16/mask) ne sont pas modifiées par la couleur. Rejet si densité déclarée insuffisante, provenance manquante, empreinte ou raccord invalide ; reproduction indépendante à la validation, aucune modification du master. Pas de reconstruction de relief mesuré à partir du RGB. Le manifeste épingle dépendances, source, géométrie de référence, taille, droits et métriques. Staging local reliefrgb_<hash12 du manifeste> (résolutions et provenance distinctes), pas de collision avec les révisions relief_ procédurales. Loader de revue vérifie contrat, empreintes et taille, conserve l'image depth CPU, expose source et manifeste à l'export ; la validation Python doit précéder le staging. La galerie hybride/benchmark continue de sélectionner les études procédurales relief_, pas les nouveaux candidats, pour préserver les comparaisons historiques.

Déposer l'archive de conversation dans assets/materials/source/incoming/ (ignoré Git) depuis le poste qui exécute Godot. Le transfert Chat On Steroids save_image n'identifie pas le chat source ; aucun transfert automatique réussi. Le pipeline se lance depuis prototypes/fps-sandbox :

```sh
python tools/materials/import_original_sources.py assets/materials/source/incoming/Ostravon_Sources_Originales_20261212.zip --native-2k --relief-rgb
python tools/materials/import_original_sources.py assets/materials/source/incoming/Ostravon_Sources_Originales_20261212.zip --native-2k --relief-rgb --stage
```

Sans --stage, aucune écriture de candidat ; avec --stage chaque révision conforme est installée localement sans écrasement. --relief-rgb est indépendant de l'acceptation de l'ancien albédo canonique, le microrelief historique et le 2K canonique gardent leur dépendance antérieure. Le code de sortie signale tout rejet même si d'autres candidats ont réussi. L'enduit utilise toujours le contrat organique 1K. Le groupe de trois sources produirait au plus 11 candidats (5 par structuré, 1 enduit) si tous passent. Pour un seul candidat :

```sh
python tools/materials/prepare_relief_source.py prepare brick_red clay.png /tmp/clay-relief --origin "source originale; identifiant" --rights "droits à vérifier" --swatch-m 0.4 --size 2048 --confirm-original
python tools/materials/prepare_relief_source.py validate /tmp/clay-relief
python tools/materials/prepare_relief_source.py stage /tmp/clay-relief
godot --headless --path . --script res://tests/material_relief_rgb_probe.gd -- /tmp/review-fixtures
```

Le probe attend exactement deux candidats RGB 1K/2K par famille sous son dossier d'intégration isolé. Validation sur fixtures synthétiques : quatre candidats complets 1K/2K reconstruits, cinq cartes de données pixel-identiques à l'étude analytique de même résolution, staging isolé, import groupé dry-run brique couleur/micro/RGB relief conforme ; 3 nouveaux tests Python et 3 tests de bundle existants, 172 assertions Godot ciblées (42 nouvelles, 130 régression), 106 sidecars. Preuve docs/material-evidence/relief-rgb-integration.json. Les nouvelles sources réelles n'ont pas été chargées dans Godot et aucun benchmark/pack export/régression globale dans cette passe. Priorité : transférer le lot, examiner les candidats réels sous les six éclairages et en mouvement, qualifier microrelief et roughness sans déductions arbitraires du RGB.

## Audit CPU des véritables sources et sonde six éclairages — 12 décembre 2026

Le transfert des images vers le poste demeure bloqué : save_image direct et via exec ne reconnaissent pas le chat d'origine, et la connexion de lecture du navigateur signale elle aussi l'absence de contexte d'origine. Le dépôt Linux reste accessible ; incoming est vide. Ne pas substituer de fixture à une source réelle et ne pas publier les images sans qualification des droits.

Le lot Ostravon_Sources_Originales_20261212.zip a été relu dans l'environnement de conversation : CRC, trois empreintes SHA256, RGB 1254² sans ICC et manifeste conformes. Les corps de 27 fonctions de calcul et leurs empreintes de fichiers d'origine ont été exportés depuis f202207 (archive JSON des fonctions, SHA256 7c0cdab00cc1e259e946c1888c9227792c65b80fda902c5ff49a40d5b6295343). Les modules et constantes d'appel ont été reconstitués dans l'environnement de calcul, sans réécriture des corps. NumPy 2.3.5 / Pillow 12.3.0, différents du poste (2.5.4 / 13.0.0). Le rapport CPU obtenu a été transféré comme données et vérifié par SHA256 b52ad307e0ef056a1e7aa675ddb71b18f6c95a40039f4168af96c03f18df542a, et chaque empreinte du fichier source de la recette correspond au code du dépôt. Ce n'est pas une validation complète du package épinglé, un staging sur le poste, ni une qualification Godot.

| Source réelle | Résolution | Max ratio valeur (4 cartes) | Max ratio gradient (4 cartes) |
|---|---:|---:|---:|
| Pavés | 1024 | 1,0000 | 1,0385 |
| Pavés | 2048 | 1,0256 | 1,0192 |
| Enduit | 1024 | 1,0769 | 1,0769 |
| Briques | 1024 | 0,7857 | 0,8000 |
| Briques | 2048 | 0,7368 | 1,0000 |

5/5 passent le seuil inchangé 1,5. Sur les quatre variantes structurées, vérification de l'identité pixel des cinq cartes de données de relief et de tous les pixels masque <=127. Enduit : microrelief estimé de la luminance, non mesuré. Les ratios ne démontrent ni absence universelle de répétition visible, ni réalisme. Planche de conversation Ostravon_Cartes_PBR_Originales_Revue.jpg (SHA256 5b733a187977e376eacde2b99caa99c07f08c9b09754437d60f96f917a3c6de8), recadrage métrique identique 1K/2K, pas de rendu moteur. Rapport complet docs/material-evidence/original-rgb-cpu-audit.json.

Nouveau script audit_original_rgb_sources.py : relit le lot par le validateur existant, vérifie le SHA du ZIP et les identités des trois sources, exécute les recettes du poste et relève les empreintes des pixels et les métriques par carte ; aucun staging. Mode fixture explicitement séparé. Sur poste, relancer dès dépôt du ZIP avant import. Sonde material_original_light_probe.gd : sélection par identité source et résolution (ambiguïtés refusées) ; pour les matériaux structurés A étude procédurale de même résolution, B RGB + relief, égalité SHA256 des cinq cartes de données obligatoire, POM 24 couches, variation macro désactivée. Enduit A master actuel, B candidat natif triplanaire ; géométrie/cartes/import diffèrent, comparaison non isolée de l'albédo. Une vue 1280×720 effective, caméra non interpolée, AA désactivé, trois poses fixes (0,8 m proche ; 2,5 m angle rasant 20° ; 12 m sur surface 20 m) et six éclairages, 36 captures par résolution/matériau, 180 pour les cinq variantes. Fichier résultats atomique après chaque capture, empreintes et matrice A/B vérifiées par compare_original_light.py ; différences d'image et non score de réalisme. Pas de benchmark ni mesure en mouvement dans cette sonde.

Les références procédurales 2K ont été construites et validées dans .godot/original-light-baselines (brique relief_a7742c25901d, pavé relief_e89a5f23c632) pour ne pas modifier la sélection historique des études 1K. Elles sont locales et ignorées Git. Test logiciel sur fixtures : 2 captures 1K brique et matrice complète 36 captures 2K pavé à 320×180, 18 paires ; strictement séparées des sources réelles. Rapport docs/material-evidence/original-light-fixture.json, 4 tests Python, refus des fixtures sans option, 106 sidecars. Pas de régression globale ni nouvel export pack. Les captures réelles des nouvelles sources restent à réaliser.

Reproduction depuis prototypes/fps-sandbox (Python NumPy/Pillow de production) :

```sh
python tools/materials/audit_original_rgb_sources.py assets/materials/source/incoming/Ostravon_Sources_Originales_20261212.zip /tmp/actual-rgb-audit.json
python tools/materials/import_original_sources.py assets/materials/source/incoming/Ostravon_Sources_Originales_20261212.zip --native-2k --relief-rgb --stage
godot --path . --rendering-method forward_plus --script res://tests/material_original_light_probe.gd -- --material=brick_red --size=1024 --output=res://.godot/original-brick-1k
godot --path . --rendering-method forward_plus --script res://tests/material_original_light_probe.gd -- --material=brick_red --size=2048 --baseline-root=res://.godot/original-light-baselines --output=res://.godot/original-brick-2k
python tools/materials/compare_original_light.py .godot/original-brick-2k /tmp/original-brick-2k-summary.json
python tools/materials/test_original_light_comparison.py
```

Répéter pour cobble_stone (1K/2K) et plaster_aged (1K). Dossiers de sortie neufs. Pour reproduire les deux baselines 2K sur un autre poste, appeler build_structured_relief.build(id, dossier_temporaire_neuf, 2048), puis stage(dossier_temporaire, Path(".godot/original-light-baselines")) depuis tools/materials dans PYTHONPATH. Ne pas ajouter les références 2K au dossier historique des candidats 1K. Les sources RGB du lot sont générées et non scannées, le réalisme doit être examiné sous éclairage réel de moteur ; prioriser la qualification de la matière et de la réponse PBR avant promotion.

## Micro-normales RGB + relief diversifié — 12 décembre 2026

Nouveau profil de revue indépendant `reliefmicro_<hash12 manifeste>`, à partir d'une révision `reliefrgb_` validée. Recette `relief_rgb_micro.py` (SHA256 31628cd09b2269fab165b16f2c9873cc48ee7fffdef596a6c9fac03dc897fb21). Filtrage périodique bande de log-luminance en unités métriques, rayons de 1,6 et 8 mm arrondis en texels, érosion carrée des faces solides et fondu interne ; aucun support sur le joint ou sa bordure. Amplitude signée maximale 0,30 mm brique / 0,45 mm pavé, bornée par la plage de hauteur initiale. Ajout uniquement de la pente du delta aux pentes des normales existantes (+Y OpenGL, Z protégé à 0,05). Normalisation et quantification, conservation octet pour octet des normales non affectées. Carte auxiliaire micro_delta16.png : zéro 32768, amplitude/32767 par niveau, jamais échantillonnée en jeu. Le signe du relief dérivé de la couleur reste une hypothèse ; aucun scan, aucune déduction de rugosité ou d'occlusion depuis la couleur. Même shader POM, profondeur, hauteur de base, masque, albédo, ORM et source inchangés. Aucun coût de lecture de texture supplémentaire à résolution égale ; coût GPU effectif non remesuré.

Calcul sur quatre variantes des véritables sources, dans l'environnement de conversation, depuis les rasters RGB + relief du précédent audit (NumPy/Pillow différents du poste). Corps de la nouvelle recette byte-identique à celui du dépôt. Brique 1K/2K : RMS delta 0,08585/0,08918 mm, normales modifiées 46,70/46,98 %, angle P95 sur pixels modifiés 6,585/9,303°. Pavé : RMS 0,15407/0,15720 mm, normales modifiées 56,13/55,93 %, angle 10,610/14,428°. Les quatre rasters passent les ratios de raccord inchangés, avec normales de joint strictement identiques. Ces mesures n'évaluent pas le réalisme. Archive de conversation Ostravon_Microrelief_Original_1K_2K.zip, 24 550 097 octets, SHA256 2039046b7d1e70ac15386785ae1f9886de8201cb0dbe002375c8e78096aef878 : quatre paires normales/deltas, rapport et recette, CRC/SHA vérifiés. Ce sont des cartes de revue, pas un package de staging ni des masters.

Le builder `prepare_relief_micro.py` valide le parent, reconstruit indépendamment la couleur et la géométrie depuis l'original, reproduit les normales et le delta, vérifie les empreintes des cartes inchangées et le gate de raccord. Nouveau contrat distinct épinglé par le loader éditeur ; affiche RGB + MICRORELIEF, conserve POM et provenance, aucun changement des anciennes révisions. Les quatre fixtures synthétiques 1K/2K ont été préparées, revalidées et stagées dans un dossier isolé. 160 assertions Godot ciblées (36 intégration, 42 RGB, 47 lab, 19 revue, 16 inspecteur), 3 tests Python recette et 4 comparateur, 106 sidecars. Quatre captures Forward+ logiciel 320×180 sur fixtures, une paire par matériau 2K à 0,8 m au soleil direct, écart RGB moyen 0,386/0,498 sur 255. Ce ne sont pas les véritables sources. La sonde six éclairages accepte --micro : A RGB + relief, B micro-normales, six cartes/fichiers non-normal SHA identiques, caméra et POM identiques ; les matrices précédentes restent compatibles. Preuve docs/material-evidence/relief-micro-original-cpu.json. Pas de nouvel export pack, benchmark RTX, régression globale ni promotion. Le transfert Chat On Steroids échoue encore faute de contexte du chat d'origine ; ZIP original accessible côté conversation mais incoming Linux vide.

```sh
python tools/materials/prepare_relief_micro.py prepare assets/materials/source/candidates/brick_red/reliefrgb_HASH /tmp/brick-micro-new
python tools/materials/prepare_relief_micro.py validate /tmp/brick-micro-new
python tools/materials/prepare_relief_micro.py stage /tmp/brick-micro-new
godot --path . --rendering-method forward_plus --script res://tests/material_original_light_probe.gd -- --micro --material=brick_red --size=2048 --output=res://.godot/original-brick-micro-2k
python tools/materials/compare_original_light.py .godot/original-brick-micro-2k /tmp/original-brick-micro-2k-summary.json
```

Remplacer HASH par la vraie révision, répéter sur les deux familles/résolutions, dossiers neufs. Le parent RGB et le micro doivent être stagés ; la comparaison micro ne nécessite pas les baselines relief isolées 2K. Priorité : transfert puis revue effective en Godot, notamment lumière rasante et bruit temporel, avant de modifier les masters ou la rugosité.

## Préfiltrage de rugosité des mipmaps — 12 décembre 2026

Référence native : Godot 4.5, https://docs.godotengine.org/en/4.5/tutorials/3d/3d_antialiasing.html (texture roughness limiter) et https://docs.godotengine.org/en/4.5/tutorials/assets_pipeline/importing_images.html. Préférer le mécanisme natif à l'import pour les futurs masters après qualification. Les candidats ImageTexture du laboratoire ne traversent pas cet import ; nouveau filtre local opt-in specular_mip_filter.gd. RGB8 carré puissance de deux 2–2048, copie de l'ORM et des normales, recalcul des mips non renormalisés pour conserver la longueur du vecteur moyen ; correction seulement du canal G des mips >0. Roughness perceptuelle r, proxy de dispersion max(0,1-longueur-0,008), r' = min(1,r+0,15,(r^4+0,5*dispersion)^(1/4)), quantification 8 bits et jamais de diminution. Approximation bornée de variance, pas une intégration exacte de la BRDF GGX, ni mesure de rugosité de la matière. Paramètres expérimentaux. Base, AO et métal identiques ; aucun nouveau sampler ou instruction du shader. Cache d'une texture ORM filtrée par candidat local, création synchrone ponctuelle (mesures de construction dans preuve, non temps frame), mémoire temporaire et copie supplémentaire dans le lab. Pas de mutation du maître, du réglage global screen-space roughness limiter ou des imports.

Option « B : rugosité des mipmaps (exp.) », désactivée par défaut, réservée au candidat local sec, normales ×1, sans vieillissement, avec mipmaps. Cache paresseux, réinitialisé à chaque révision ; valeur effective à l'export JSON. La carte d'inspection reste celle du master chargé, base inchangée. Le mode POM conserve les checks d'identité puis substitue uniquement l'ORM filtrée dans la variante de revue. Les mêmes conditions sont requises pour interpréter le résultat. Préparation sur quatre fixtures 1K/2K ; 7 assertions autonomes CI, 44 intégration, 47 lab, 19 revue, 16 inspecteur =133, 5 tests Python comparateur, 106 sidecars.

Audit CPU des véritables cartes (micro-normales brique/pavé, normales enduit), analogue NumPy avec réduction 2×2 RGB8 et arrondi demi-supérieur testé sur un petit échantillon Godot, pas un readback exact du moteur. Rapport de conversation Ostravon_Rugosite_Mipmaps_Audit_CPU.json SHA256 bbc6a5e0991b1df52330e0f07cdf4471cee6a40ab11368d363f102a46025362f. Roughness moyenne de base 0,824 brique/pavé, 0,849 enduit ; augmentation moyenne mip4 brique 1K/2K 0,00819/0,00593, pavé 0,00741/0,00526, enduit 1K 0,000096. Maximum local sur toute pyramide 0,0353/0,0549, 0,0392/0,0510 et 0,0118. Aucun indice de réalisme à partir de ces chiffres.

Sonde material_original_light_probe.gd --roughness-mips : même candidat A et B, POM 24 identique pour structuré, native triplanaire identique pour enduit. Seule ORM filtrée B ; 48 frames de stabilisation après changement lumière puis 12 par capture A/B/A. Comparateur exige contrôle A/A et signale les paires contaminées (seuil provisoire mean <=0,02/255 et fraction de pixels >8 <=0,0001). Première campagne RTX 72 captures non contrôlées : écarts importants liés à historique de lumière, exclue. Campagne corrigée : 108 captures 320×180 Forward+ RTX3060 sur fixtures 2K, 36 triplets A/B/A (6 lumières ×3 vues ×2 matériaux), A/A pixel-identique 36/36. Maximum moyenne absolue A/B sur image entière 0,08387/255 brique, 0,26361/255 pavé ; aucun pixel avec canal >8 niveaux. C'est un diagnostic d'effet statique, pas une démonstration de réduction du scintillement en mouvement. Aucun coût GPU mesuré pour cette passe. Preuves docs/material-evidence/specular-mip-controlled-rtx3060.json ; captures locales .godot/specular-mip-controlled-brick_red et -cobble_stone. Les vrais originaux restent hors poste, aucun rendu réel de ces sources, pas de régression globale ni nouvel export pack.

```sh
godot --headless --path . --script res://tests/material_specular_mip_test.gd
godot --headless --path . --script res://tests/material_specular_mip_probe.gd -- /tmp/review-fixtures
godot --path . --rendering-method forward_plus --script res://tests/material_original_light_probe.gd -- --roughness-mips --material=brick_red --size=2048 --output=res://.godot/original-brick-filter-2k
python tools/materials/compare_original_light.py .godot/original-brick-filter-2k /tmp/original-brick-filter-2k-summary.json
```

Le probe intégration attend deux révisions micro par famille (1K/2K). Sans --fixture, la sonde de rendu exige les empreintes des véritables sources, résolution 720p. Le filtre reste expérimental ; la priorité de production n'est pas d'accentuer arbitrairement la rugosité des matières déjà mates, mais de qualifier leur réponse physique et la stabilité en mouvement, puis comparer le mécanisme natif d'import avant promotion.

## Diagnostic temporel du préfiltrage spéculaire — 12 décembre 2026

Sonde matérielle material_specular_motion_probe.gd, séparée des mesures statiques précédentes. Même candidat micro-normal 2K, matériau ORM natif sans déplacement POM (isoler l'effet du filtre), surface plane 20 m, caméra orthographique frontale (hauteur de vue 1,8 m), orientation fixe et translation latérale de 0,25 pixel à chaque pose 640×360. 24 poses (déplacement total 28,75 mm), 48 frames de stabilisation par passe, trois frames à chaque pose, aucune mesure de vitesse temps réel. Éclairage direct fixe sans ombres, ciel fixe, AA/TAA désactivés, échelle 1 ; interpolation caméra désactivée localement. Passes A (ORM standard), B (ORM filtrée), A contrôle, A à résolution 2× (1280×720) ; 96 captures/cas. Le comparateur vérifie les empreintes des fichiers, la matrice, les poses, la taille et l'identité des sources, et refuse les fixtures sans option explicite. Le contrôle A/A doit être exact dans le recadrage fixe de 16 pixels (aucune interprétation si échec). La référence 2× non filtrée est réduite par moyenne 2×2 en espace linéaire d'affichage, reconvertie en sRGB ; ce n'est pas une référence physique de BRDF ou un rendu convergé. Calcul des RMSE RGB sur 255 niveaux, et des variations du résidu par rapport à cette référence entre poses successives, sans compensation de flux optique. Ce dernier indicateur n'est pas une mesure absolue du scintillement perceptuel.

Trois cas réalisés sur RTX3060, Forward+ Vulkan : brique/pavé fixtures micro-normales 2K à rugosité de recette ~0,82 et stress pavé sur la même fixture avec roughness uniformément forcée à 64/255 (~0,25). Le stress n'est pas un matériau original mesuré, ni une proposition de transformer la pierre en surface brillante. Il vérifie la sensibilité du protocole à une BRDF plus étroite. 288 captures vérifiées SHA256, contrôles exacts 72/72 dans le recadrage, 4 tests Python, 133 assertions Godot de régression ciblées, 106 sidecars. Aucun timing GPU dans cette campagne (readback séparé de toute future mesure de performance).

| Cas | RMSE référence A/B | Variation RMSE résidu A/B | Réduction variation |
|---|---:|---:|---:|
| Brique mate | 3,48875 / 3,44135 | 1,30762 / 1,30417 | 0,264 % |
| Pavé mat | 3,02279 / 2,98374 | 1,53428 / 1,52755 | 0,438 % |
| Stress pavé brillant | 12,43977 / 11,30222 | 7,65997 / 6,98456 | 8,817 % |

Les écarts sont exprimés en niveaux RGB sur 255. Gain face à la référence 2× de 1,36 %, 1,29 %, 9,14 % respectivement. Effet négligeable sur les deux matières mates dans cette scène ; intérêt possible pour les matériaux plus spéculaires, à vérifier avec le filtre natif d'import et des scènes réelles (perspective, déplacement, éclairage, compression, TAA, GPU cible). Ne pas généraliser à la rugosité des autres familles à partir d'une fixture stress. Conserver l'option locale par défaut désactivée, pas de changement des masters. Les véritables sources générées ne sont pas présentes sur le poste, incoming toujours vide. Pas de qualification originale, nouvelle exportation, régression globale ni mesure RTX4070. Décision provisoire : arrêter l'optimisation itérative de ce filtre sur les deux matières mates, avancer sur les sources originales et les autres familles de matériaux, puis qualifier les cas brillants lorsque les matériaux correspondants seront disponibles.

```sh
godot --path . --rendering-method forward_plus --script res://tests/material_specular_motion_probe.gd -- --material=brick_red --output=res://.godot/specular-motion-real-brick
python tools/materials/compare_specular_motion.py .godot/specular-motion-real-brick /tmp/specular-motion-real-brick-summary.json
python tools/materials/test_specular_motion.py
```

Le probe exige les révisions micro 2K et un dossier neuf, RTX Forward+ réel ; --fixture --root=... permet le test séparé, --stress uniquement avec --fixture. --allow-fixture requis côté comparateur. Preuves docs/material-evidence/specular-motion-rtx3060.json, captures locales .godot/specular-motion-brick_red, -cobble_stone et -stress.

## Sources originales enfin intégrées au poste — 12 décembre 2026

Le blocage de transfert mentionné dans les sections précédentes est levé : ZIP original 12 231 977 octets, SHA256 `17096e6ffd2cf1eee45b532ab1d0f6690ddccd2b48714b9cabfcc19d8a68d46f`, décodage Base64, CRC ZIP et trois empreintes des sources vérifiés. Les sources (1254²) et cartes candidates restent dans l'espace d'auteur local ignoré par Git, pas dans le dépôt public. L'audit CPU réel sur le poste passe les cinq variantes au seuil de raccord inchangé 1,5 ; onze candidats RGB et quatre microreliefs métriques sont préparés, validés et stagés. Aucun master n'est remplacé.

La sonde `material_original_light_probe.gd --controlled` applique désormais A/B/A aux comparaisons RGB et micro normales (48 frames après changement d'éclairage et 12 par capture). `--appearance=macro` compare le même candidat micro 2K, POM 24, macro 0 contre 0,14 ; `--appearance=wet` conserve cette macro et compare humidité 0 contre 0,75. La variation par pierre demandée est 0,10 (sans effet sur la brique). Six éclairages et trois vues à 1280×720, Forward+ RTX3060, sans fixture. Le comparateur vérifie les empreintes, la matrice et les contrôles. L'exploration initiale sans troisième capture est exclue ; les passes micro interrompues sous Wayland sont refaites sous X11. Les écarts ne sont pas un score de réalisme.

Observations : grain argileux et minéral plus convaincant ; brique encore trop orange et uniforme, pavé répétitif à grande échelle malgré la macro, enduit moins artificiel mais vieillissement insuffisant. Microrelief discret. L'humidité est un réglage artistique, pas une mesure de BRDF. Les candidats restent en revue jusqu'aux validations visuelles, compression/mipmaps de production, stabilité et budget en scène mixte. Les valeurs et hashes effectivement collectés sont dans `docs/material-evidence/original-rgb-real-rtx3060.json` ; planches et captures locales `.godot/material-original-real/`.

```sh
python tools/materials/import_original_sources.py --help
godot --display-driver x11 --disable-vsync --path . --rendering-method forward_plus --script res://tests/material_original_light_probe.gd -- --controlled --material=brick_red --size=2048 --output=res://.godot/review-brick-rgb
godot --display-driver x11 --disable-vsync --path . --rendering-method forward_plus --script res://tests/material_original_light_probe.gd -- --appearance=macro --material=brick_red --size=2048 --output=res://.godot/review-brick-macro
python tools/materials/compare_original_light.py .godot/review-brick-macro /tmp/review-brick-macro-summary.json
godot --display-driver x11 --disable-vsync --path . --rendering-method forward_plus --script res://tests/material_original_performance_probe.gd -- --material=brick_red --size=2048 --output=res://.godot/review-brick-perf
```

La nouvelle sonde de performance mesure séparément du readback, à 1920×1080, 60 frames de chauffe et 180 échantillons par cas, caméra mobile, surface de 20 m, natif/macro/POM macro/POM humide (enduit natif), CPU/GPU/frame p50/p95/p99, mémoire moteur, draws et compilation. Elle emploie les véritables candidats en ImageTexture non compressée, pas les imports finaux. Ne pas déduire une performance MMORPG ni les autres plateformes de cette scène isolée. 16 tests Python ciblés et vérifications syntaxiques Godot réussis.

Provenance : les conditions européennes OpenAI attribuent à l'utilisateur les droits sur les sorties dans la mesure permise par la loi ; cela n'est pas une garantie d'exclusivité ou de non-contrefaçon. Voir https://openai.com/fr-FR/policies/eu-terms-of-use/. Conserver les sources, leurs empreintes et les métadonnées ; vérifier le contexte et les droits des éléments tiers avant toute distribution. La provenance contractuelle ne transforme pas un candidat en master qualifié.

Campagne réelle terminée : 13 matrices (5 RGB, 4 micro, 2 macro, 2 humidité), 702 captures vérifiées, 234/234 contrôles conformes. Cette étape valide la reproductibilité du diagnostic de revue, non le statut master.

Timing RTX3060 terminé : cinq variantes, 17 cas et 3 060 échantillons valides CPU/GPU. GPU p95 (ms) : brique 1K natif 1,244 / POM macro 1,562 ; 2K 1,160 / 1,625 ; pavé 1K 1,275 / 1,879 ; 2K 1,160 / 1,884 ; enduit 1K natif 1,303. Mémoire vidéo moteur ~197 Mio en 1K structuré et ~249 Mio en 2K, allocations du moteur entier dans la sonde, pas empreinte d'un matériau isolé. Le POM est plus coûteux que le natif, particulièrement sur le sol ; les différences de résolution restent modestes dans ce test unique. Pas de conclusion comparative définitive sans répétitions, matériaux compressés, scènes mixtes et second GPU. Le rapport contient également CPU/frame p50/p95/p99, mémoire, draws et temps de chargement.

## Extension RGB organique et variation de la brique — 12 décembre 2026

Nouveau pipeline review-only `tools/materials/prepare_organic_rgb.py` : béton lisse (2,08 m / relief maximal 2 mm / rugosité 0,58–0,80), béton brut (1,23 m / 7 mm / 0,76–0,94), asphalte (3 m / 8 mm / 0,79–0,96). Ces profils sont des hypothèses artistiques, pas des mesures de surface. Source PNG RGB 1040–1365 px, recouvrement contigu vers 1024², hauteur 16 bits, normales dérivées de cette hauteur, ORM diélectrique et profondeur inverse. Validation CPU par reproduction exacte des cartes et empreintes ; staging atomique. Seuil de raccord inchangé 1,5. Pas de génération 2K artificielle. Le loader de revue accepte le nouveau contrat et vérifie l'identité de révision et les empreintes des fichiers. Les maîtres restent inchangés.

Première source réelle béton lisse (ChatGPT générée le 12/12, 1254², SHA256 `46d762bb949c4d0ca2fbf954d047cdb93c8ea77b8f472c8244b9bafa13d4984b`) : révision `organicrgb_44952cbeccf5` stagée localement, ratio maximum 1,1304. Le laboratoire sélectionne le candidat, active le shader stochastique sur surfaces à UV métriques et revient au maître intact. Les autres générations ressemblent également au béton lisse ; ne pas les étiqueter béton brut ou asphalte. Leurs sources distinctes restent à réaliser.

La variation par élément de maçonnerie est désormais disponible pour les candidats brique à relief analytique (grille 8×20, phase nulle, rangées décalées), en mode macro/POM ; l'ancien maître et le contrat pavé restent inchangés. Le contrôle utilise une amplitude bornée à 0,20 ; effet modeste, pas de correction de teinte. Ne pas généraliser à d'autres dispositions.

Revue réelle RTX3060 Forward+ 1280×720 : deux vues béton A maître procédural / B RGB et deux vues brique A variation 0 / B variation 0,20 sur le même candidat micro 2K, lumière directe, 12 captures et quatre contrôles A/A pixel-identiques. Résultats `docs/material-evidence/organic-rgb-brick-review-rtx3060.json`. Le nouveau béton est plus fin et moins artificiel ; la brique gagne légèrement en variation mais sa teinte chaude et son uniformité distante restent à améliorer. Deux tests Python, 274 assertions MaterialVisuals, 47 MaterialLab et test local béton réussis. Pas de nouveau benchmark de performances, promotion maître ou export.

```sh
python tools/materials/prepare_organic_rgb.py prepare concrete_smooth assets/materials/source/incoming/concrete_smooth_original.png /tmp/concrete-review --origin "provenance exacte" --rights "déclaration vérifiée"
python tools/materials/prepare_organic_rgb.py stage /tmp/concrete-review
godot --headless --path . --script res://tests/material_organic_rgb_probe.gd -- organicrgb_44952cbeccf5
godot --display-driver x11 --disable-vsync --path . --rendering-method forward_plus --script res://tests/material_organic_brick_review_probe.gd -- res://.godot/organic-brick-review-new
```

Sources et preuves visuelles locales : `.godot/material-organic-rgb/`, `assets/materials/source/incoming/`, `assets/materials/source/candidates/`. Les captures et textures ne sont pas publiées.

## Production parallèle par familles — 12 décembre 2026

Premier lot de la roadmap à 18 matériaux. Les trois recettes de maçonnerie et les trois profils organiques existants sont conservés sans changement de leurs empreintes. Nouveaux modules `prepare_terrain_rgb.py` (4 profils terrain) et `prepare_equipment_rgb.py` (8 profils métaux, composites et organiques d'équipement) : source RGB originale 1040–1365 px, reconstruction périodique 1K, hauteur 16 bits, normale métrique, ORM et profondeur, reproduction CPU, SHA-256 et staging atomique. Seuil de raccord 1,5 inchangé. Pas de source externe CC0 ni de texture fixture en revue réelle.

Les profils reprennent les échelles métriques existantes pour les matériaux déjà catalogués. Quatre nouvelles entrées logiques sont ajoutées en statut pending, sans maître : aluminium peint, composite carbone, cuir (surface acoustique/physique provisoire fabric), tissu technique. Le catalogue contient 23 identités logiques au total, dont 18 dans cette roadmap. Les autres identités préexistantes restent disponibles. Le Material Lab accepte les nouveaux contrats à empreinte de recette fixe, affiche un candidat B seul quand A n'a pas encore de maître, et ne promeut rien. Projection directionnelle conservée pour acier, carbone, bois et tissu ; pas de mélange stochastique sur ces matériaux. L'acier brossé utilise l'anisotropie native 0,65 ; les shaders de variation/humidité existants ne sont pas utilisés sur ce candidat pour ne pas supprimer sa réponse anisotrope. Rugosité et metallic sont des choix artistiques ; l'oxydation est estimée par une règle chromatique à vérifier, non une segmentation physiquement mesurée. Aluminium peint intact : metallic 0 ; écaillage avec masque métal explicite à réaliser plus tard.

Source réelle acier brossé `steel_plate_original.png` (1254², SHA256 `9c6166d9f202d88f80bdad9fcf33264e7d8b29ee0f2bb919335df5c2df89bc45`, gen d08b8c84-1b7d-43c1-a0f4-55241617174b), révision locale `equipmentrgb_c93a1f8da649`, ratio maximal de raccord 1,5. Revue RTX3060 Forward+ 1280×720, 2 distances × 2 éclairages × A/B/A = 12 captures ; 4 contrôles A/A pixel-identiques. Deux premières tentatives de la nouvelle sonde écartées (typage GDScript corrigé). Grain directionnel plus crédible de près ; bandes répétitives distantes, pas de qualification master. Aucun nouveau benchmark de performances. Rapport `docs/material-evidence/equipment-steel-review-rtx3060.json` ; captures locales `.godot/material-family-rgb/steel-render-v2/`.

Audit indépendant `audit_family_rgb_batch.py` : 5/18 identités alimentées, 17 révisions avec original, 13 sources manquantes, zéro erreur ou source dupliquée entre IDs. Contrôle en lecture seule des identités, déclarations, fichiers et empreintes ; pas de reproduction des cartes, certification de provenance ou preuve de réalisme. Les 18 profils de préparation sont disponibles, pas 18 matériaux produits. Deux workers maximum dans la configuration Chat On Steroids ; génération d'images indisponible dans leurs sessions. Deux générations hors sujet (maquettes de tableau de bord) ont été rejetées ; leurs visuels et chiffres ne sont pas des preuves.

Tests : 2 équipement, 5 terrain, 4 audit Python, 145 assertions du nouveau loader (fixtures temporaires uniquement), 118 catalogue, 278 MaterialVisuals, 51 MaterialLab, et test réel de chargement du béton lisse réussi. Pas d'export ni remplacement de maître.

```sh
python3 tools/materials/audit_family_rgb_batch.py
python tools/materials/prepare_terrain_rgb.py prepare soil_dry assets/materials/source/incoming/soil_dry_original.png /tmp/soil-review --origin "provenance exacte" --rights "déclaration vérifiée"
python tools/materials/prepare_terrain_rgb.py stage /tmp/soil-review
python tools/materials/prepare_equipment_rgb.py prepare steel_plate assets/materials/source/incoming/steel_plate_original.png /tmp/steel-review --origin "provenance exacte" --rights "déclaration vérifiée"
godot --display-driver x11 --disable-vsync --path . --rendering-method forward_plus --script res://tests/material_family_rgb_review_probe.gd -- steel_plate equipmentrgb_c93a1f8da649 9c6166d9f202d88f80bdad9fcf33264e7d8b29ee0f2bb919335df5c2df89bc45 res://.godot/family-steel-review-new
```

Suite : produire les 13 sources RGB distinctes manquantes (architecture 2, terrain 4, métaux/futuriste 4, organiques 3) et les stagér en parallèle via les recettes disponibles. Qualifier les cartes réelles et la scène mixte avant promotion. Ne pas refaire les cinq sources validées sans motif.

## Génération locale des 13 sources manquantes — 12 décembre 2026

Le blocage de génération conversationnelle est levé : `tools/materials/generate_local_rgb_batch.py` utilise directement l'installation ComfyUI existante et le modèle FLUX.3 image klein INT8 convrot, encodeur Qwen3-VL 4B INT8 convrot et VAE Flux2, sans serveur, téléchargement ni installation. Environnement d'inférence : `ComfyUI/.venv/bin/python` (PyTorch 2.12.1+cu130, RTX3060). Ne pas confondre avec `standalone-env/bin/python`, utilisé pour la reconstruction PBR CPU et sans PyTorch. Le premier essai en mode mémoire minimale encode sur CPU ; le lot final utilise le mode mémoire par défaut et pré-encode les prompts en groupe, libère l'encodeur puis réutilise le modèle de diffusion. Le lot final a terminé 12/12, après l'essai asphalte réussi : 13/13 images PNG RGB natives 1152², 8 étapes Euler/simple, CFG 1, prompts et seeds indépendants. Médiane 7,740 secondes de génération/décodage sur les onze cas après le premier du lot ; hors pré-encodage, chargement, audit et préparation PBR. Ce n'est pas une mesure de temps complet par source.

L'importeur `import_family_rgb_batch.py` exige une liste explicite de sources visuellement acceptées, vérifie PNG, SHA-256, identité et métadonnées, refuse les doublons inter-ID et toute substitution, copie l'original canonique sans écraser et appelle le backend de famille. Il permet de reprendre sur une source déjà validée (revalidation exacte, pas de révision dupliquée) ; les erreurs individuelles sont rapportées. Un seul writer de staging à la fois. Les cinq tests ciblés passent. Les sidecars originaux sont préservés dans `assets/materials/source/incoming/provenance/local-flux3-20261212/` (ignoré), et les métadonnées/empreintes dans `docs/material-evidence/local-flux3-source-batch.json`. Les fichiers de poids sont identifiés par leurs noms et tailles ; leurs empreintes complètes et conditions de redistribution restent à qualifier.

Les 13 sources ont été inspectées visuellement et acceptées comme candidats, avec réserves (grain trop contrasté de l'asphalte, aluminium peint et polymère à différencier davantage). Aucun tableau de bord généré utilisé. Les 13 reconstructions sont stagées, validées par reproduction et raccords <=1,5 ; audit indépendant `--require-complete` : 18/18 identités alimentées, 30 révisions avec original, 0 erreur, 0 doublon inter-ID, 0 source manquante. Les quatre familles sont désormais complètes en **revue**, aucun maître promu. Voir le rapport versionné pour les révisions et ratios exacts. La génération RGB et les estimations de relief/ORM ne constituent ni un scan physique ni une preuve de photoréalisme.

```sh
# Utiliser les chemins réels de l'installation et des poids.
python tools/materials/generate_local_rgb_batch.py concrete_rough soil_dry --dry-run
python tools/materials/generate_local_rgb_batch.py concrete_rough soil_dry --comfy /path/to/ComfyUI --model-root /path/to/models --out .godot/new-rgb-batch
# Après inspection réelle de chaque source, avec Python CPU/Pillow/NumPy :
python tools/materials/import_family_rgb_batch.py .godot/new-rgb-batch --accept concrete_rough soil_dry
python3 tools/materials/audit_family_rgb_batch.py --require-complete
```

La commande d'exemple ne remplace jamais un original existant ; les matériaux déjà stagés sont repris uniquement si les octets et la provenance correspondent. Les nouvelles révisions d'une source différente nécessitent une procédure de revue explicite. Prochaine étape : qualification visuelle des candidats dans Godot, correction artistique ciblée, imports compressés/mipmaps et scènes mixtes.

Galerie GPU réelle des 13 nouveaux candidats : `tests/material_family_rgb_gallery_probe.gd`, un seul viewport 960×540, 2 distances, lumière neutre, Forward+ RTX3060, 9 A/B (maître actuel) et 4 B seuls (sans maître). 44 captures vérifiées (16 issues des quatre matériaux entièrement capturés avant timeout de la première passe ; 28 de la reprise avec aperçu actif). Deux captures partielles de sable exclues. Rapport `docs/material-evidence/local-flux3-gpu-gallery-rtx3060.json`. Ce n'est ni un contrôle A/B/A ni un benchmark. Les planches locales sont dans `.godot/material-family-rgb/` (architecture-terrain-gpu-gallery.jpg, equipment-gpu-gallery.jpg). Tous les candidats chargent réellement ; défauts visibles : contours trop marqués de l'asphalte, bandes et quadrillage distants de l'aluminium/polymère/carbone/tissu, uniformité du terrain, corrosion très contrastée. Priorité suivante : correction de raccords perceptuels et anti-répétition (les ratios numériques seuls sont insuffisants), distinction artistique, puis scène mixte et qualification des imports de production. Aucun maître promu.

```sh
godot --display-driver x11 --disable-vsync --path . --rendering-method forward_plus --script res://tests/material_family_rgb_gallery_probe.gd -- res://.godot/material-family-rgb/gallery-jobs.json res://.godot/new-family-gallery
```

## P3 — Affinage perceptuel par familles — 12 décembre 2026

Deux workers ont réalisé des traitements déterministes en parallèle, à partir de cartes parentes RGB immuables. `refine_rgb_perceptual.py` : six matériaux d'équipement, correction de luminance basse fréquence par filtrage gaussien périodique en espace linéaire, moyenne de couleur contrainte, amplitude bornée et repli déterministe si raccord hors seuil. Les quatre cartes géométriques/ORM sont inchangées ; orientation des fibres et anisotropie native conservées. `refine_rgb_environment.py` : neuf matériaux, gain basse fréquence borné, correction des contours sombres de l'asphalte et désaturation pondérée par le masque d'oxyde existant. L'asphalte et le béton brut réduisent le contraste de hauteur autour de 0,5 de respectivement 35 % et 10 % ; normales métriques et profondeur sont régénérées. Tous les ORM sont inchangés. Ce sont des choix artistiques, pas du de-lighting physique mesuré.

Nouveau contrat `family-refined-rgb-v1` / `refinedrgb_<manifest_sha12>`, avec source originale identique, identité du parent, SHA du manifeste parent et des recettes, cartes et statistiques. `prepare_refined_rgb.py` valide complètement le parent, reconstruit les cartes, vérifie les raccords au seuil 1,5 et stage une nouvelle révision sans écrasement. L'audit vérifie la filiation ; le chargeur Godot vérifie les empreintes des recettes et le parent réel avant de charger le candidat. Les contrats antérieurs restent valides ; l'import original continue de sélectionner la révision initiale pour la revalidation et n'est pas confondu avec une reconstruction raffinée.

15 révisions raffinées produites et validées (15 IDs non legacy), 45 révisions avec original, 18/18 identités alimentées, 0 erreur d'audit et 0 doublon inter-ID. Ecart-type de luminance linéaire après filtre large circulaire rayon 64 px : baisse de 82,7 % aluminium/polymère, 76 % carbone, 74,5 % tissu, 63,2 % acier brossé, 50,3 % sable, 39,5 % chêne, 39,1 % terre, 34,7 % roche, 23,7 % herbe ; rapport du résidu fin (rayon 4 px) après/avant 0,955–1,002 selon matériau. Ces statistiques ne mesurent ni le réalisme ni la variation d'environnement souhaitable. Le seuil de raccord reste inchangé.

Galerie réelle sur RTX3060 : 15 comparaisons parent/raffinement × 2 distances × 2 côtés = 60 captures 960×540 vérifiées, sous le même éclairage neutre. Rapport `docs/material-evidence/refined-family-rgb-gallery-rtx3060.json` ; planches locales `.godot/material-family-rgb/refinement/{environment,equipment}-comparison.jpg`. Bandes aluminium/polymère/acier nettement atténuées, quadrillage carbone/tissu encore présent, asphalte toujours trop proche d'un agrégat grossier, variation macro du terrain nécessaire, corrosion plus douce. Pas de score de réalisme, d'A/B/A, de test de mouvement ou de benchmark. 21 tests Python ciblés et 157 assertions Godot passent ; réimport réel asphalte idempotent.

```sh
python tools/materials/prepare_refined_rgb.py assets/materials/source/candidates/asphalt_road/organicrgb_ffb899026324
python3 tools/materials/audit_family_rgb_batch.py --require-complete
godot --display-driver x11 --disable-vsync --path . --rendering-method forward_plus --script res://tests/material_family_rgb_gallery_probe.gd -- res://.godot/material-family-rgb/refinement/gallery-jobs.json res://.godot/refined-gallery-new
```

Suite : correction des raccords perceptuels directionnels et des mipmaps/filtrage, nouvelle source asphalte plus fine si nécessaire, variantes artistiques structurées brique/pavé/enduit, variation spatiale terrain. Puis qualification des imports GPU compressés, scènes mixtes, budgets et RTX4070. Aucune promotion de maître ni merge dev.

## P3/P4 — Variantes originales et premiers imports compressés

Trois nouvelles sources FLUX.3 locales natives 1152² : asphalte fin, aluminium peint gris clair, polymère anthracite. Le mode `--variant refinement` emploie trois prompts dédiés. L'importeur `--alternative` exige une source canonique et un candidat existants, préserve les anciens fichiers, enregistre l'original et le sidecar de provenance dans `incoming/alternatives/<id>/<sha256>/`, et utilise le même contrat de famille avec une nouvelle identité. Les trois révisions sont validées par reproduction et raccords au seuil 1,5 ; réimport idempotent. Audit : 18/18 IDs, 48 révisions, zéro erreur/doublon inter-ID. Galerie 12 captures réelles RTX3060 (2 distances × 3 matériaux × A/B contre candidat raffiné antérieur). Asphalte plus crédible et fin ; aluminium/polymère distincts mais bandes lumineuses réintroduites, à raffiner avant promotion. Voir `docs/material-evidence/alternative-source-review-rtx3060.json`.

`directional_tile_diagnostics.py` analyse albédo, normales et ORM à plusieurs niveaux de mip CPU, en comparant bandes larges et anomalie de bord. Le diagnostic carbone/tissu ne montre pas de saut de raccord sévère : il révèle une composante de rugosité basse fréquence persistante (écart-type approximatif 0,0122/0,0124), et une variation de longueur résultante des normales du tissu aux mips. Une isolation GPU rugosité constante / normales désactivées doit précéder la correction ; aucune correction directionnelle supplémentaire n'est revendiquée. Rapport synthétique `docs/material-evidence/directional-grid-diagnostic.json`.

P4 démarré : `stage_compressed_review.py` prépare un projet Godot isolé sous .godot, sans modifier la bibliothèque de production. Import réel des 15 révisions raffinées antérieures, 60 cartes runtime 1K, desktop BPTC/RGTC, profondeur lossless, 11 niveaux de mipmaps (base incluse). La sonde `tests/material_compressed_review_probe.gd` est copiée dans le projet isolé et exécutée avec Forward+ RTX3060. 60/60 textures chargées, 80,001 Mio de payload d'image total (environ 5,33 Mio par matériau), 77 871 174 octets de fichiers ctex. Erreur absolue moyenne 8 bits médiane/max par carte : albédo 1,2257/2,8951 ; normales RG 1,5924/5,8197 ; ORM 0,5238/0,7577 ; profondeur 0/0. Ces valeurs ne mesurent ni les erreurs angulaires ni le réalisme ou les performances. Pas de mesure de VRAM totale. Les fichiers source sont lus directement seulement pour l'audit isolé, non en export. La première erreur de compilation de la sonde a été corrigée (format image retourné sous forme d'enum). Import mobile, qualification visuelle/temporelle et scènes mixtes restent ouverts.

```sh
python tools/materials/import_family_rgb_batch.py .godot/material-family-rgb/p3-second-pass --alternative --accept asphalt_road aluminum_painted technical_polymer
python tools/materials/stage_compressed_review.py --out .godot/material-compressed-review/fresh
godot --headless --path .godot/material-compressed-review/fresh --editor --import
cp tests/material_compressed_review_probe.gd .godot/material-compressed-review/fresh/review_probe.gd
godot --display-driver x11 --path .godot/material-compressed-review/fresh --rendering-method forward_plus --script res://review_probe.gd
```

Preuves dans `docs/material-evidence/compressed-review-rtx3060.json`. Les sources et projets isolés restent ignorés par Git ; aucun maître promu, aucun merge dev. Les trois variantes nouvelles, les briques/pavés/enduit, le mobile et la RTX4070 ne sont pas inclus dans le premier test de compression.

## P3/P4 — Affinage des variantes, isolation directionnelle et scène mixte

Trois révisions dérivées des nouvelles sources : `refinedrgb_185db754d8d1` (asphalte), `refinedrgb_732b3276fa53` (aluminium), `refinedrgb_ff12f3e14aca` (polymère). Reproduction CPU et seuil de raccord inchangé ; écart-type de luminance large réduit respectivement de 23,0 %, 82,7 %, 82,6 %. 12 captures parent/raffinement, SHA vérifiés. Audit 18/18 IDs, 51 révisions, zéro erreur/doublon inter-ID. L'outil de staging compressé accepte désormais `--revision ID=REVISION` répétable et refuse un choix ambigu (5 tests). Aucune promotion.

Sonde `material_directional_isolation_probe.gd` : 28 captures réelles à 960×540, carbone/tissu, deux distances, cas natif/rugosité constante/normales désactivées/les deux, avec 12 retours A/A pixel-identiques. Le quadrillage carbone persiste même dans le cas combiné ; normales et rugosité ne suffisent pas à expliquer le défaut. Il reste à isoler albédo, AO, motif périodique et filtrage UV. Pas de correction directionnelle revendiquée.

Sonde `material_compressed_mixed_probe.gd` dans le projet isolé run01 : 15 révisions raffinées antérieures, 41 objets, 40×20 m, 1080p, même trajet, 60 frames de chauffe et 180 échantillons par mode. Textures natives triplanaires, y compris les matériaux directionnels : ce n'est pas une qualification artistique UV directionnelle. Profondeur résidente mais non échantillonnée. Payload compressé/non compressé 80,001/200 Mio ; mémoire vidéo rapportée par Godot 198,52/378,50 Mio ; GPU p95 0,805/1,002 ms ; frame p95 7,307/1,897 ms. Un seul passage de chaque mode (compressé d'abord), pas de conclusion globale FPS ; répliquer en alternant l'ordre. Trois vues comparatives (MAE image 8 bits 0,408–0,509), très peu de différences de compression visibles dans cette scène technique. Pas de scène MMORPG, RTX4070, mobile ou qualification des trois nouvelles variantes.

Terrain : `create_layered_material` accepte quatre matériaux ORM explicites, sans fallback ; `patch_strength` opt-in, défaut 0. Modulation des poids automatiques par bruit continu en coordonnées monde, normalisation, conservation de la couverture peinte, atténuation selon l'empreinte pixel. Aucun fetch supplémentaire (12 par fragment). 90 assertions terrain réussies. Sonde `material_terrain_candidate_patch_probe.gd` : quatre vrais candidats raffinés, 1280×720, A/B/A à 0/0,8/0, contrôle exact, différence moyenne 0,223/255 sur l'image entière ; effet discret, pas une solution complète à la répétition du terrain. Les maîtres et comportements par défaut restent inchangés.

Rapports : `docs/material-evidence/{alternative-refinement-review-rtx3060,directional-isolation-rtx3060,compressed-mixed-scene-rtx3060,terrain-candidate-patch-rtx3060}.json`. Planches locales `.godot/material-family-rgb/p3-third-pass/`.

```sh
python tools/materials/stage_compressed_review.py --out .godot/material-compressed-review/selected --revision asphalt_road=refinedrgb_185db754d8d1 --revision aluminum_painted=refinedrgb_732b3276fa53 --revision technical_polymer=refinedrgb_ff12f3e14aca
godot --display-driver x11 --disable-vsync --path . --rendering-method forward_plus --script res://tests/material_directional_isolation_probe.gd -- res://.godot/fresh-directional
godot --display-driver x11 --disable-vsync --path . --rendering-method forward_plus --script res://tests/material_terrain_candidate_patch_probe.gd -- res://.godot/fresh-terrain
# Copier la sonde mixte dans le projet isolé déjà importé, exécuter chaque mode séparément :
godot --display-driver x11 --disable-vsync --path .godot/material-compressed-review/run01 --rendering-method forward_plus --script res://mixed_probe.gd -- --mode compressed
```

Suite : maçonnerie, trames directionnelles, terrain à grande échelle, sélection des nouvelles révisions dans les imports, répétitions des mesures, qualification mobile et RTX4070. Aucune promotion maître ni merge dev ; droits de redistribution à vérifier.

## P3/P4 — Maçonnerie, trames directionnelles et bibliothèque complète compressée

Maçonnerie : `masonry_artistic_review.py` produit trois variantes isolées (jamais stagées). Parents réels brique 2K reliefmicro_d856c3bc6caa, pavé 2K reliefmicro_1440663d9a35, enduit 1K generated_539e0518ac8d ; seuls les octets albédo changent. Désaturation brique 28 % en linéaire et variation bornée par élément, mortier préservé ; dispersion inter-briques +12,1 %, étendue moyenne entre canaux -31,4 %. Pavé dispersion inter-éléments +20,8 %. Enduit contraste de vieillissement existant très discret (max 1/255). Raccords <=1,5, quatre tests CPU, 18 captures A/B/A et six contrôles identiques. La brique est moins orange ; les deux autres gains restent modestes.

Trames : `material_directional_albedo_isolation_probe.gd` réalise 28 captures et 12 contrôles exacts, albédo constant (moyenne linéaire), AO désactivée, et combinaison. La grille résiduelle disparaît presque avec albédo constant, non avec AO seule ; source dominante identifiée dans cet éclairage. `directional_albedo_review.py` traite les enveloppes périodiques de luminance et de contraste à plusieurs échelles en préservant la porteuse du tissage. Les autres cartes sont byte-identiques. Deux variantes isolées, trois tests CPU. Carbone : écart-type large -83,7 %, moyen -68,0 %, corrélation fine 0,9977, rapport RMS fin 0,983. Tissu : -84,4 %, -65,4 %, corrélation 0,9978, RMS 0,985. 12 captures A/B/A et quatre contrôles exacts : grille fortement atténuée, tissage proche préservé, bandes faibles résiduelles. Pas de preuve en mouvement. `material_isolated_albedo_review_probe.gd` compare les variantes aux parents vérifiés, sans les intégrer en production.

Compression : staging explicite des trois matériaux historiques avec vérification des manifestes, 1K/2K natifs, six tests. La scène mixte étendue comporte 18 matériaux, 72 cartes, 47 objets, UV métriques structurés/directionnels et triplanaire organique, anisotropie acier. Quatre passes 1080p RTX3060 (raw A, compressed A, compressed B, raw B), 60 frames de chauffe, 180 mesures par passe. Payload 320/128,001 Mio, mémoire vidéo moteur 558,529/270,555 Mio (brut/compressé). GPU p95 raw 1,031/1,041 ms vs compressé 0,955/0,964 ms ; frame p95 1,616/2,645 vs 1,421/1,340 ms. Cette scène technique n'est pas le jeu ; profondeur résidente non échantillonnée, pas de POM, streaming, réseau ni physique. Les trois sources alternatives affinées sont utilisées ; les cinq variantes isolées de ce lot ne sont pas incluses. 72 imports desktop vérifiés et 105 imports desktop+mobile (15 matériaux, dont 30 ASTC et 15 ETC2) produits dans deux projets isolés ; aucun test sur appareil mobile ni RTX4070. Premier chargement 2K corrigé : validation explicite des dimensions numériques JSON au lieu de comparaison d'arrays de types différents.

Rapports : `docs/material-evidence/{all18-compressed-architecture-rtx3060,directional-albedo-isolation-rtx3060,masonry-artistic-review-rtx3060,directional-albedo-refined-rtx3060}.json`. Toutes les preuves locales sont liées par SHA. Les originaux et variantes restent locaux, les 51 révisions du catalogue inchangées. Prochaine étape : intégrer les variantes isolées avec filiation immuable et refaire une sélection compressée finale, puis terrain grande échelle, exports/plateformes et vérification droits avant promotion. Aucun maître promu ni merge dev.

## P5 — Sélection finale candidate et export Linux isolé

Cinq variantes artistiques intégrées par `stage_artistic_rgb.py` : brique artisticrgb_e5aa3e4a1985, pavés artisticrgb_07ce29d93189, enduit artisticrgb_56fe6e8bb066, carbone artisticrgb_d3879b63df1d, tissu artisticrgb_92490837c5e9. Contrat artistic-albedo-rgb-v1, parent et empreinte épinglés, original et cartes non-albédo identiques, reproduction complète CPU, raccords max 0,778/1,026/1,059/1,394/1,038. Audit 18/18 matériaux, 56 révisions, zéro erreur/doublon inter-ID. Chargeur Material Lab compatible avec les cinq révisions et héritage du relief 2K, 55 assertions locales réelles. 5 tests de staging artistique et 6 de compression passent.

Sélection explicite des 18 candidats (y compris les trois alternatives affinées et les cinq variantes artistiques) dans le projet isolé run04-final18. 126 fichiers ctex attendus et vérifiés : 72 desktop, 36 ASTC et 18 ETC2. Quatre passes 1080p RTX3060, 47 objets, 180 mesures/passe : GPU p95 compressé 0,992/0,990 ms vs brut 1,022/1,053 ms ; frame p95 1,676/1,463 vs 1,355/1,859 ms, résultat de fluidité global mitigé. Payload 128,001 vs 320 Mio ; mémoire moteur 270,555 vs 558,529 Mio. Pas de physique, streaming, POM ou réseau. Les douze captures importées automatiquement par la seconde passe éditeur sont exclues de l'inventaire runtime et de l'export.

`prepare_export_pack_review.py` et `material_export_pack_probe.gd` préparent et vérifient un export Linux local isolé : 119 793 920 octets de PCK, exécutable template Godot 4.7.2, 72 textures chargées depuis le PCK, 128,001 Mio, mipmaps complets et aucun PNG brut nécessaire. Le test doit être lancé dans un dossier ne contenant que le binaire et son PCK de même nom : le premier essai --main-pack était incompatible avec le template compilé sans path override, et le lancement dans le projet source lisait les PNG locaux. Aucun export public ni export complet du jeu. Pas de runtime mobile/RTX4070.

Terrain macro breakup : deux bandes continues en coordonnées monde, amplitude bornée et atténuation selon empreinte pixel, aucun fetch supplémentaire, aucune modification des poids/UV/normales. Opt-in, défaut 0, intensité 0..1, échelle 2..64 m. 107 assertions terrain réussies. Sonde 64×64 m, 64 chunks, quatre matériaux réels, contrôle A/B/A exact (0/0,8/0, échelle 8 m). Différence moyenne RGB 2,427/255 sur l'image entière ; variation visible mais géométrie de test répétitive, pas de benchmark temporel. Les comportements par défaut restent inchangés.

Rapports : `docs/material-evidence/{artistic-rgb-staging,final18-compressed-export-rtx3060,terrain-breakup-64m-rtx3060}.json`. Les fichiers de création et les candidats restent locaux ; droits de redistribution et transfert des assets restent à traiter. Aucune promotion de maître ni merge dev.

## P5 — Traçabilité, transfert local et Arena Lab

Revue documentaire de 18 sources (5 ChatGPT, 13 FLUX.3 Image Klein), conditions officielles et empreintes des trois poids locaux actuels dans `docs/material-evidence/final18-rights-review.json`. Les droits sur les sorties ne constituent pas une licence de redistribution automatique. Correspondance avec les poids officiels et décision de licence des assets encore ouvertes.

L'outil `build_candidate_transfer.py` produit une archive locale de la sélection, parents et originaux, avec contrôle d'intégrité et extraction dans une quarantaine neuve. Archive réelle de 495 633 784 octets, 18 sélectionnés, 38 révisions avec parents, 302 fichiers, 13 sidecars de provenance. Trois tests passent, extraction réelle vérifiée. Aucun poids de modèle ni publication. Rapport `docs/material-evidence/final18-local-transfer.json`.

`material_gameplay_candidate_probe.gd` extrait la géométrie statique de l'Arena Lab réel, sans scripts de jeu ni simulation. 34 des 56 surfaces remappées à six candidats, marquages conservés. Quatre passages 1080p RTX3060, 180 mesures chacun. Payload 24/72 Mio compressé/brut ; GPU p95 1,151/1,139 contre 1,274/1,258 ms ; frame p95 1,650/1,677 contre 1,739/1,694 ms. Trois poses alignées : écart RGB moyen 0,455–0,683/255. Pose zéro mal alignée malgré stabilisation supplémentaire, exclue. Triplanaire métrique, pas de qualification UV directionnelle, gameplay, POM, réseau ni mobile. Rapport `docs/material-evidence/final18-arena-geometry-rtx3060.json`.

Suite : décision des droits, transfert effectif et contrôle destinataire, tests RTX4070/mobile et véritable intégration gameplay. Aucun maître promu ni merge dev.

## P5 — Activation dans l'Arena Lab jouable et répétition destinataire

L'intégration locale optionnelle `labs/arena_lab/arena_candidate_materials.gd` remplace uniquement les matériaux des 34 surfaces revues de l'Arena Lab (6 IDs, 18 cartes compressées, 22 surfaces conservées). Vérification préalable de la sélection, des preuves versionnées, de la géométrie et des imports ; activation atomique, restauration des références originales, aucun fallback PNG. Défaut désactivé ; interdit en mode réseau et hors environnement éditeur local. Les maîtres et scènes TSCN restent inchangés.

16 assertions locales réelles réussies, dont échec atomique si surface modifiée, restauration, collision et blocage réseau. Tests Arena Lab existants : 27/27 sans revue, 28/28 avec revue. Deux passages GPU réels avec joueur, HUD, collisions et physique à 60 Hz, en 1280×720 RTX3060 : même parcours de trois points, 303 ticks de déplacement et mêmes positions finales (toit à 3,200016 m), six captures vérifiées. Il ne s'agit pas d'un benchmark de performance, ni d'une qualification temporelle complète, ni d'une session avec bots ou réseau. Les affectations restent des choix artistiques de revue. Les comparaisons locales se trouvent sous `.godot/material-gameplay-review/live/`.

Activation manuelle locale :
```sh
godot --path . res://labs/arena_lab/arena_lab.tscn -- --arena-material-review
```
Requiert les imports de revue run04-final18 vérifiés. Sans ces données, le mode reste désactivé. L'API est `set_candidate_materials_enabled(bool)`, `candidate_materials_report()`.

`prepare_device_review.py` vérifie la quarantaine et son manifeste indépendant, reconstruit les 18 candidats exacts dans un projet isolé neuf, prépare les sondes et un plan de qualification destinataire. Quatre tests ciblés. Répétition locale réelle depuis la quarantaine final18 : 72 imports desktop produits, 72 textures chargées sur RTX3060, payload 128,001 Mio, mipmaps vérifiées. Cette répétition ne constitue pas un transfert effectif ni une qualification RTX4070. Le mode mobile prépare les imports, pas un test appareil ni un APK validé.

Rapports : `docs/material-evidence/{final18-live-arena-rtx3060,final18-recipient-rehearsal-rtx3060}.json`. Suite : qualification réelle sur les autres appareils, bots et mouvement visuel approfondi, décision de licence et promotion de production. Aucun maître promu ni merge dev.

## P5 — Android physique et entraînement à trois bots

Reconstruction depuis la quarantaine des 18 candidats exacts, 126 imports desktop/mobile. Une APK debug locale distincte du jeu (`org.ostravon.materialreview`) a été exportée et vérifiée avec le SDK Android 36 et JDK 21, sans modification des réglages éditeur globaux. Sur Mi 10 Pro Android 13 / Adreno 650 / Vulkan Mobile, `material_android_review_probe.gd` a chargé 72/72 textures depuis l'APK, mipmaps complets et PNG sources absents. 18 sphères PBR rendues, 120 frames de validation, résolution 2340×1080 ; payload 134 219 162 octets, APK 148 086 456 octets. La profondeur est résidente mais non échantillonnée. Ce n'est pas un benchmark de gameplay ni de tenue thermique. L'application a été arrêtée après le test et reste installée localement ; aucune publication. Première tentative de lancement visait l'activité interne non exportée, corrigée en résolvant l'activité MAIN/LAUNCHER. Rapport récupéré directement du stockage de l'application par ADB run-as et vérifié. Rapport versionné : `docs/material-evidence/final18-android-mi10pro.json`.

Reproduction locale Android : préparer un projet destinataire neuf avec `prepare_device_review.py --target mobile`, importer ses textures, puis `prepare_export_pack_review.py <projet>`. Remplacer le script pack_probe.gd par `tests/material_android_review_probe.gd`, le type de nœud de pack_probe.tscn par Node3D, sélectionner le renderer Mobile dans project.godot (renderer/rendering_method et renderer/rendering_method.mobile = "mobile"), et remplacer le preset Linux par un preset Android debug arm64-v8a. Inclure runtime_selection.json, exclure review_manifest.json, logs, rapports de benchmark et sources de revue hors ressources importées. Utiliser un identifiant de package distinct, le SDK et JDK 21 déjà présents et une clé debug locale (jamais versionnée). Exporter avec `godot --headless --path <projet> --export-debug "Android local review" <chemin-apk-absolu>`, vérifier la signature avec apksigner, installer via ADB sur l'appareil de test autorisé, résoudre l'activité MAIN/LAUNCHER et la lancer. Récupérer `files/material_android_report.json` par `adb exec-out run-as org.ostravon.materialreview cat files/material_android_report.json` après la fin du test ; contrôler le JSON avant de l'accepter.

`material_arena_training_live_probe.gd` : deux sessions réelles de 12 s simulées/720 ticks à 60 Hz en 1280×720, trois bots actifs, projectiles, seed et entrées programmées, 40 tirs joueur et deux morts/réapparitions joueur dans chaque session. Tirs bots 18/15 et trajectoires divergentes. Frame p95 origine/candidat 8,990/8,582 ms ; p99 14,077/14,952 ms ; intervalles process_frame, non temps GPU exclusif. Le focus final diffère entre processus. Premiers essais rejetés à cause du focus et d'une divergence entre taille de texture déclarée et image capturée sous mise à l'échelle de l'écran ; les dimensions réelles des captures sont contrôlées. La passe candidate signale au nettoyage 16 instances ObjectDB et 10 ressources encore utilisées : cause non isolée, pas de qualification de fuite mémoire longue durée. Aucun résultat de performance causale ni de stabilité temporelle stricte revendiqué. Voir `docs/material-evidence/final18-training-three-bots-rtx3060.json`.

```sh
# Utiliser un XDG_DATA_HOME temporaire différent à chaque passage.
XDG_DATA_HOME="$(mktemp -d)" godot --path . --rendering-method forward_plus --windowed --script res://tests/material_arena_training_live_probe.gd -- --mode=candidate --output=.godot/material-gameplay-review/fresh-training --seconds=12
python tools/materials/material_release_readiness.py --review .godot/material-compressed-review/run04-final18/review_manifest.json --evidence-dir docs/material-evidence --root assets/materials/source --quarantine .godot/material-transfers/quarantine-final18 --archive .godot/material-transfers/final18-review.zip --report-only
```

Le contrôle de préparation à la publication est en lecture seule et fermé par défaut : identité exacte de sélection et preuves épinglées, inventaire et filiation des sources, imports, PCK, transfert local, droits et rapports de revue. Les huit contrôles techniques disponibles passent, dont les nouvelles preuves Android et entraînement. Quatre tests Python ciblés réussis. La promotion et la publication restent interdites par ce contrôle : droits/licence et décision propriétaire, RTX4070, qualification mobile complète (dont iOS), intégration production du jeu restent ouverts. Le code de sortie --report-only indique seulement le succès de la revue technique desktop historique ; lire chaque statut de contrôle. Aucun maître promu ni merge dev.

## P5 — Galerie Android 60 s et fermeture des sondes

Le Mi 10 Pro (Adreno 650, Vulkan Mobile, 2340×1080) a rendu les 18 matériaux dans la galerie animée pendant 60,001 s, 2701 frames, environ 45 FPS malgré une limite de 60 demandée. Six fenêtres de mesure : p95 22,363–22,521 ms, mémoire vidéo moteur constante 204826688 octets. Batterie USB en charge : 30,5–30,7 °C, statut thermique Android 0 aux neuf mesures. PSS après chargement 282626–291092 Kio ; pas de température GPU interne disponible. Le premier polling hôte a expiré avant récupération, mais le rapport complet a été récupéré ensuite depuis les données privées de l'application et son log a confirmé la fin. APK debug signé, installation locale, application arrêtée après test. Ce test n'est ni un benchmark du jeu ni une qualification thermique de longue durée.

Nouvel outil `prepare_android_review.py` : clonage isolé neuf de la sélection épinglée, 72 cartes et 126 imports vérifiés (54 mobiles), preset ARM64/Mobile, documentation de préparation SDK/JDK/signature locale, aucune clé ou réglage global copié. Quatre tests réussis, répétition réelle de préparation réussie. Exemple :

```sh
python tools/materials/prepare_android_review.py --source .godot/material-compressed-review/run04-final18 --out .godot/material-compressed-review/android-fresh
```

La sonde d'entraînement libère maintenant explicitement ses connexions, restaure les matériaux, arrête les entrées, libère la scène et attend la fin de son nettoyage avant de quitter. Les premières répétitions de 12 s ont néanmoins signalé 27/7 instances/ressources côté candidat et 50/23 côté origine. La dernière paire de 10 s avec logs verbeux ne présente aucun avertissement dans les deux modes. La résolution est réappliquée après initialisation des préférences. Ce résultat ne démontre pas la cause du problème intermittent ni sa résolution définitive ; aucune modification du gameplay de production. Rapports : `docs/material-evidence/{final18-android-soak-mi10pro,arena-training-teardown-rtx3060}.json`.

Le contrôle de préparation à la publication reconnaît le test Android 60 s ; promotion toujours bloquée par les droits/licence, RTX4070, iOS et intégration de production. Aucun maître promu ni merge dev.

## P5 — Ressources natives runtime et architecture Android

Le nouvel outil `prepare_runtime_material_library.py` produit un projet isolé avec 18 ressources ORMMaterial3D natives sous `res://assets/materials/runtime_candidates/<id>/material.tres`, 72 cartes runtime vérifiées et leurs sidecars d'import. Aucun original d'auteur, parent ou poids de modèle copié. Projection triplanaire monde pour l'organique, UV métriques pour le structuré/directionnel, anisotropie acier 0,65, mipmaps anisotropes. Profondeur séparée, non échantillonnée. Quatre tests Python. Staging desktop 72 imports ou mobile 126 imports ; la qualification effective des ressources natives est desktop uniquement.

Premiers exports binaires : le chargeur a identifié que Godot ORMMaterial3D n'enregistre pas les scalaires metallic/roughness (usage 0). Le test initial attendait metallic=1, alors que le défaut exporté est 0. Le contrat natif n'écrit plus ces propriétés non stockées ; les cartes ORM restent la référence. Sonde GPU acier A/B/A à 640×480 : images identiques pour les deux scalaires modifiés (0/1), contrôle positif de teinte différent. Ce test ne couvre qu'une scène et un matériau. Le paquet final Linux a chargé les 18 ressources via ResourceLoader et les 72 cartes compressées, mipmaps complètes, PNG bruts absents, payload 134219162 octets, PCK 119922804 octets. Lancement dans dossier contenant uniquement le binaire et son PCK. Aucun master modifié.

```sh
python tools/materials/prepare_runtime_material_library.py --source .godot/material-compressed-review/run04-final18 --out .godot/material-compressed-review/runtime-fresh --target desktop
```

Importer avec Godot, copier la sonde `tests/material_runtime_library_pack_probe.gd` dans le projet isolé, créer une scène Node avec cette sonde et configurer le preset Linux incluant runtime_manifest.json. Exporter le PCK et lancer dans un dossier isolé avec le template Linux de même nom. La sonde `material_runtime_orm_scalar_probe.gd` s'exécute dans le projet isolé importé (hors PCK) pour contrôler les propriétés scalaires.

Android : nouvelle option `prepare_android_review.py --scene architecture` (par défaut gallery), cinq tests ciblés. APK debug arm64 signé, Mi 10 Pro / Adreno 650 / Vulkan Mobile, 2340×1080. 18 matériaux, 47 objets, UV métriques structurés et directionnels, triplanaire organique, 72 textures résidentes et formats natifs ASTC/ETC2 contrôlés. Caméra en déplacement 30,004 s, 1347 frames, ~44,9 FPS, p95 22,410 ms, p99 22,788 ms, max 100,919 ms. Mémoire vidéo moteur 214782400 octets au pic, payload total 134219162 octets dont 100664736 échantillonnés. Batterie 30,5 °C aux observations, statut thermique 0. Deux captures réelles vérifiées par SHA, rapport récupéré depuis le stockage privé après troncature du JSON dans logcat. APK local uniquement, arrêté après test. Pas de gameplay, streaming, réseau ni benchmark GPU isolé.

```sh
python tools/materials/prepare_android_review.py --source .godot/material-compressed-review/run04-final18 --out .godot/material-compressed-review/android-architecture-fresh --scene architecture
```

Preuves : `docs/material-evidence/{final18-native-runtime-library-rtx3060,final18-android-architecture-mi10pro}.json`. Les deux nouvelles portes de qualification passent ; 13 tests Python ciblés réussis. L'intégration des ressources natives dans le jeu, leur qualification sur mobile, le gameplay mobile complet, RTX4070, iOS et les droits restent ouverts. Aucun maître promu, aucun merge dev ni publication des assets.

## P5 — Ressources natives dans un export de l'Arena Lab

Mode local optionnel `--arena-runtime-material-review` ou API `set_runtime_materials_enabled(bool)`, interdit en réseau/serveur et dans les exports non marqués `material_runtime_review`. Désactivé par défaut, exclusif avec la revue historique. Chargeur natif indépendant des caches de revue : manifeste épinglé, ResourceLoader des .tres, 24 cartes des six matériaux (18 échantillonnées, six profondeurs vérifiées), 34 surfaces appliquées atomiquement, 22 préservées, restauration. Acier et chêne dupliqués en triplanaire monde sans anisotropie pour les CSG aux UV non métriques ; ressources natives intactes. Les presets habituels excluent le répertoire runtime_candidates et le manifeste ; Git les ignore.

`prepare_game_runtime_review.py` produit un projet local neuf à partir des ressources de jeu versionnées et de la sélection native épinglée, exclut les sources de création et références, crée un preset Linux ou Android isolé, sans credentials ni cache. Quatre tests de préparation. Le manifeste desktop est conservé comme identité ; les sidecars sont régénérés pour la cible (72/126 imports). Données utilisateur séparées.

```sh
python tools/materials/prepare_game_runtime_review.py --source .godot/material-compressed-review/runtime-final18-v3 --out .godot/material-compressed-review/game-runtime-fresh --target linux
```

Importer le projet avec Godot puis exporter le preset "Linux local runtime review" en PCK et lancer dans un dossier isolé avec le template Linux de même nom. La scène de sonde lance le vrai Arena Lab, pilote le joueur sur trois points, contrôle les trois configurations d'armes et restaure les matériaux. RTX3060 : parcours complet 303 ticks à 60 Hz, toit 3,200016 m, 3 captures 1600×900, 34 surfaces/6 matériaux, sans erreur de script dans le second export. 27 tests Arena et 15 arsenal passent. Le premier export avait un profil de projectile sniper nul (valeur par défaut de ressource perdue en export binaire) ; ajout d'un sous-profil explicite avec les mêmes valeurs par défaut, sans modification de réglage gameplay. L'éditeur a normalisé default_bus_layout.tres dans le projet isolé ; original inchangé, équivalence audio non mesurée. Pas de bots, réseau ni benchmark de performance de jeu complet.

Android : staging local et réimportation des 126 CTEX réussis, deux tentatives d'export APK ont échoué avec fseeko et "Could not unzip temporary unaligned APK" au stade d'alignement, y compris avec TMPDIR et cache sur disque. Cause non isolée, aucun APK de jeu installé ou exécuté. Les APK galerie et architecture antérieurs restent validés. Rapports : `docs/material-evidence/{final18-native-game-linux-rtx3060,final18-native-game-android-export-blocker}.json`. Le nouveau contrôle Linux natif passe ; publication/promotion restent bloquées. Aucun maître promu ni merge dev.

## P5 — Déblocage APK et UV métriques multiplateformes

Diagnostic du blocage Android précédent : strace a capturé 2831 erreurs EDQUOT (quota disque dépassé) pendant l'écriture ZIP et des ressources temporaires ; /tmp est un tmpfs avec usrquota. Le ZIP incomplet provoquait les erreurs fseeko et l'échec d'alignement. TMPDIR/XDG_CACHE_HOME seuls ne suffisaient pas, y compris avec sortie sous HOME. Solution locale : dossier temporaire dédié sur ext4 et montage privé de /tmp via bubblewrap, sans modification de quota ni montage global. L'exporteur produit alors un APK non signé (signature automatique échoue dans ce contexte). Alignement et signature debug avec SDK déjà installé, hors namespace ; vérification apksigner v2/v3 et zipalign réussies. Aucune clé copiée ou publiée.

Exemple local (dossiers neufs, SDK et clé debug existants, adapter le chemin) :

```sh
OUT="$(realpath .godot/material-compressed-review/game-runtime-android-p5)"
DEST="$HOME/.cache/ostravon-material-review/fresh"
mkdir -p "$DEST/tmp"
# Configurer le SDK/JDK et l'éditeur de revue comme décrit précédemment.
bwrap --bind / / --bind "$DEST/tmp" /tmp -- godot --headless --path "$OUT" --export-debug "Android local runtime review" "$DEST/unsigned.apk"
# Si la signature intégrée échoue, utiliser zipalign puis apksigner hors namespace
# avec la clé debug locale (ne pas versionner les mots de passe).
```

Le premier lancement Android a terminé les 303 ticks mais signalait des erreurs de traduction de touches physiques via DisplayServer sur mobile. InputBindings utilise désormais le libellé physique sans traduction sur mobile, comme en headless ; six tests Input prompts réussis.

Nouveau helper `arena_metric_box_visual.gd` : 14 CSG indépendants acier/chêne, UV en mètres par face et tangentes régénérées ; mesh enfant de mêmes dimensions et transform, CSG original conservé comme collision, rendu original désactivé par couches=0, ombres off et GI disabled. Activation préflight atomique, rollback et restauration des flags. 119 assertions sur les 14 boîtes réelles (métrique, tangentes, rayons collision identiques, restauration, rejet des transformations non métriques). Acier anisotropique natif conservé, aucun override triplanaire directionnel. Pas une conversion générale de tous les CSG ; géométrie statique indépendante uniquement.

Nouvelle paire d'exports locaux : Linux RTX3060 Forward+ 1600×900, 349 frames en 7,215 s ; Android physique Mi 10 Pro Adreno 650 Vulkan Mobile 2250×946, 354 frames en 7,694 s. Les 303 ticks/60 Hz, trois waypoints et positions finales sont identiques, 34 surfaces remappées, 14 métriques, 22 préservées, six matériaux/24 cartes vérifiées et trois configurations d'armes. Aucun ERROR dans les logs runtime de la paire finale. Six captures vérifiées et inspectées : aspect directionnel comparable, bandes répétitives de l'acier toujours visibles, rapports d'image différents. APK signé 368272026 octets, batterie 29,9–30,1 °C et statut thermique 0 aux cinq mesures. Application de revue distincte arrêtée après test et laissée installée localement. Pas de test des commandes tactiles, bots, réseau, thermique prolongée du jeu ni benchmark causal. Le précédent rapport de blocage est conservé comme preuve historique, désormais résolu pour ce test local.

Rapport : `docs/material-evidence/final18-native-metric-game-cross-platform.json`. Le nouveau contrôle de qualification passe, quatre tests de préparation et quatre de readiness réussis. Pas de promotion de maître ni merge dev ; droits, RTX4070, iOS et intégration de production restent ouverts.

## P3/P5 — Correction directionnelle acier et plan de migration

Le matériau acier sélectionné refinedrgb_330a544fec26 présente des bandes périodiques sur la rampe métrique (8,65 × 2,9 m, tuile 0,5 m, 17,3 × 5,8 répétitions). `steel_directional_band_review.py` vérifie le parent exact, puis mesure et corrige les profils moyens périodiques U/V de 1 à 12 cycles/tuile (atténuation au-delà de 8), avec conservation du signal fin et contrôle des raccords. Trois tests ciblés réussis. La variante combinée, force 0,8, réduit les écarts-types larges U/V de l'albédo de 79,8/77,1 %, de la rugosité de 76,7/74,4 %. Variations du contraste fin +0,044/+0,056 %, gradients fins dans ±1,27 %. Les normales, hauteurs, profondeur, original et canaux AO/métal sont inchangés. Ce ne sont pas des mesures de réflectance physique.

Sonde GPU `material_steel_band_render_probe.gd` dans le projet de jeu isolé importé : fixture rampe de dimensions et rotation WestRamp exactes, caméra et lumière synthétiques, RTX3060 Forward+ 960×540. 14 captures, six retours A/B/A pixel-identiques. Le premier essai cadrant surtout la tranche est écarté de l'appréciation finale. L'annulation des variations de rugosité supprime largement la grille, l'albédo plat ou les normales désactivées ne la suppriment pas ; l'anisotropie désactivée modifie le reflet mais conserve la grille. La correction de rugosité seule réduit visuellement la répétition tout en conservant le grain ; la correction combinée n'apporte pas de bénéfice évident. Comparaison brute à brute pour isoler les facteurs ; contrôle compressé distinct. La scène reste sombre et isolée, pas de qualification causale en mouvement ni sur mobile.

Variante préférée locale `.godot/steel_directional_band_review_roughness_final` : seul ORM G change, SHA d40cb1c525f6189331a419573b74f65643771fcd0719bf59c574416f60bce64d. Les cinq autres fichiers restent identiques au parent. Aucun staging dans le catalogue, aucun changement de la sélection épinglée. Rapport `docs/material-evidence/steel-directional-roughness-review-rtx3060.json`.

```sh
python tools/materials/steel_directional_band_review.py --mode roughness --out .godot/steel_directional_band_review_fresh
```

Plan de migration en lecture seule `prepare_production_material_plan.py` (cinq tests) : 23 IDs au catalogue, les 18 sélectionnés existent, 13 maîtres originaux et un natif à remplacer sur autorisation explicite, quatre entrées en attente à peupler (aluminium, carbone, cuir, tissu technique), cinq autres matériaux préservés. Aucune collision inattendue ; 14 destinations existantes nécessitent une décision de remplacement. 162 fichiers proposés (118 remplacements, 44 ajouts), 45 471 591 octets actuels contre 127 529 990 octets proposés (+82 058 399), PNG runtime, TRES et sidecars canoniques desktop/mobile uniquement. Pas une estimation de VRAM ni de PCK. Le maintien des UID, le catalogue, les backups et les imports peuvent changer ces tailles. Inventaire exhaustif et empreintes : `docs/material-evidence/final18-production-migration-plan.json`. Les treize portes techniques de revue existantes passent ; les droits/licence, décision propriétaire, RTX4070, mobile complet/iOS, intégration production et conception de rollback restent ouverts. Le plan correspond à la sélection actuelle, pas à la nouvelle variante acier.

```sh
python tools/materials/prepare_production_material_plan.py --project . --runtime .godot/material-compressed-review/runtime-final18-v3 --review .godot/material-compressed-review/run04-final18/review_manifest.json --evidence-dir docs/material-evidence --root assets/materials/source --quarantine .godot/material-transfers/quarantine-final18 --archive .godot/material-transfers/final18-review.zip
```

Suite : qualification de la variante acier en scène de jeu et après compression, nouveau contrat de candidat si retenue, recette maître dérivée explicitement de candidats et répétition atomique en quarantaine. Aucun maître promu ni merge dev.

## R1 — Réalisme architectural au-delà du PBR plat

Retour artistique utilisateur : les matériaux donnent encore une impression de papier peint. Nouveau chantier visuel distinct de la qualification technique P5 ; ne pas considérer la photoréalité comme acquise. Référence architecturale locale avec fenêtre et retours, plinthe, couvertine, appui, canalisation et coffret, cour et bâtiment de fond, sept matériaux natifs de la sélection épinglée. Trois modes comparables : PBR plat, géométrie réelle, géométrie + matière contextuelle. Cinq angles dont vue rasante. Les ressources candidates restent inchangées.

- `masonry_real_geometry.gd` : 645 briques sur façade 4,8 × 2,4 m avec ouverture, deux maillages combinés, 28 triangles/brique, joints de mortier en retrait nominal 6 mm, profondeur par brique ±1 mm, arêtes et chanfreins millimétriques variables, teinte individuelle 0,82–1,10 encodée avec compensation. UV conservant la phase du motif mais recadrées dans la terre cuite pour éviter le double joint imprimé. Retours physiques, aucune collision générée. Mortier à base de béton fin, texture à échelle adaptée.
- `realism_paving_mesh.gd` : 12 tuiles de 1,6 m, 64 segments, 8192 triangles/tuile, profondeur bornée à 18 mm échantillonnée dans la carte de profondeur, UV métriques et raccord périodique, repère tangent planaire préservé. Version initiale adaptative trop coûteuse ; primitives visibles de la vue large 894460 au premier essai contre 118832 au final. Composition et éclairage ont aussi évolué, donc pas de gain FPS causal.
- `realism_surface.gdshader` + helper : variations continues de couleur et rugosité aux échelles 5,5/1,7/0,48 m, dépôt au contact du sol, translation stochastique organique optionnelle, POM 8–16 pas avec fondu distance/angle/minification. POM actif uniquement sur béton rugueux dans la scène finale ; pas sur briques/pavés déplacés. Aucun changement de canal métallique/AO, pas de fausses ombres peintes. Le décalque de ruissellement analytique existant est placé sous l'appui dans le mode 2.
- RTX3060 Forward+ 1280×720 : trois itérations, premier rendu trop régulier/joints sombres ; révision du mortier et de l'éclairage, budget géométrique borné. 16 captures finales (3 modes × 5 vues et contrôle retour), empreintes vérifiées, retour au PBR plat pixel-identique en vue large. 31 + 16 + 18 contrôles ciblés passent. Démarrage galerie interactive vérifié sans erreur. Pas de benchmark FPS, GPU mobile ni gameplay. Le résultat reste synthétique ; variation de teinte, silhouette des briques, béton, vitrage et éclairage à améliorer.

Galerie locale préparée dans le projet de jeu isolé importé (nécessite le manifeste et les textures de revue, absents des exports normaux) :

```sh
godot --path .godot/material-compressed-review/game-runtime-linux-p5 res://labs/material_lab/material_realism_gallery.tscn
```

Captures : `.godot/material-compressed-review/game-runtime-linux-p5/.godot/realism-v3/` (comparisons 0 à 4 en JPEG, images PNG originales). Rapport versionné : `docs/material-evidence/architecture-realism-rtx3060.json`. Suite : formes irrégulières et ébréchures plausibles, variations de matière et de joints mieux réparties, béton multi-échelle, lumière indirecte et scènes de jeu représentatives, puis contrôle LOD/performance. Aucun maître promu ni merge dev.

## R2/R3 — Ébréchures, matière minérale et éclairage de revue

Le profil R1 est conservé. Le nouveau mode 3 « Matière vieillie » ajoute des ébréchures géométriques déterministes aux briques entières (coins de 5–11 mm, second coin occasionnel), sans toucher les joints, les demi-briques et ouvertures. 109 briques ébréchées sur 645, 19 012 triangles pour les briques au lieu de 18 060 (+5,27 %), deux maillages combinés, sans collision. Teintes de cuisson corrélées spatialement ; géométrie bornée et UV dans la terre cuite. Le profil ancien reste disponible.

Béton : luminance linéaire moyenne des cartes sélectionnées 0,351499 (rugueux) et 0,304248 (lisse). Nouveau traitement minéral optionnel, grain 4 mm et amas 22 mm, gradients cohérents et filtrage selon empreinte écran, pas de lectures supplémentaires de texture. Pour le béton rugueux, contraste d'albédo 0,72, facteur de normales 0,52 et POM 3 mm (contre 7 mm dans R1). Ces réglages sont artistiques, pas mesurés physiquement. Joints et vis du coffret réellement modélisés, vitrage ajusté.

Galerie : quatre modes et trois profils d'éclairage indépendants (référence, jour naturel, soleil rasant). Ciel atmosphérique, remplissage ambiant, SSIL et sonde de réflexion locale statique en option. Première version trop sombre ; rééquilibrage de la lumière. Aucun changement de réglage global. Pas de GI complète. Les profils supplémentaires sont expérimentaux.

RTX3060 Forward+ 1280×720 : 15 captures finales vérifiées, comparaison R1/R2 sous éclairage identique et retour au profil initial pixel-identique. 44 + 33 + 18 contrôles ciblés passent. Galerie démarre sans erreur. Avertissement de 7 RIDs Texture à la fermeture de la sonde d'éclairage, persistant après nettoyage explicite et test isolé SSIL désactivé : cause non isolée, pas de garantie de mémoire stable sur une longue session. Rendu encore synthétique, notamment couleur, répétition et microstructure ; pas de benchmark FPS, pas de mobile ni de jeu. Aucun maître promu.

Rapport : `docs/material-evidence/architecture-realism-r2-r3-rtx3060.json`. Captures locales : `.godot/material-compressed-review/game-runtime-linux-p5/.godot/realism-r2-final/`. Suite prioritaire : nouvelles sources artistiques et matériaux moins répétitifs, lumière indirecte et contexte plus crédibles, contrôle du changement de profil et budget LOD.

## R2/R3 — Nouvelles sources minérales et terre cuite indépendante des joints

Quatre nouveaux RGB natifs 1152² générés localement avec FLUX.3 klein INT8 (10 pas, graines 20261425–20261428, variante realism), sans téléchargement ni serveur externe : clay_plain, concrete_fine, concrete_cast, mortar_lime. Ce sont des images générées d'apparence photographique, pas des scans mesurés. Les originaux et leurs sidecars exacts restent localement dans `.godot/material-family-rgb/realism-source-r4/` et `.godot/realism-rgb-review-r4/`.

`prepare_realism_rgb_review.py` : recouvrement contigu en lumière linéaire, 1024², micro-hauteur estimée par bande passante métrique séparant pigments larges et relief fin, normales métriques depuis height16, ORM diélectrique conservateur. Raccords valeur/gradient contrôlés ≤1,5 pour cinq cartes. Échelle 0,4 m terre cuite/mortier, 1,2 m bétons. Excursion réelle estimée 0,318/0,362/0,528/0,703 mm (clay/mortar/fine/cast), pas de mesure physique. `stage_realism_rgb_runtime.py` vérifie la sélection exacte, 16 cartes et 5 manifestes copiés avec 16 sidecars desktop dans un projet isolé neuf ; pas de source auteur dans le runtime. Les exports normaux et Git excluent assets/materials/realism_review. Les cartes ont été réellement importées dans le projet de jeu isolé.

```sh
python tools/materials/prepare_realism_rgb_review.py --source .godot/material-family-rgb/realism-source-r4 --out .godot/realism-rgb-review-fresh
# Après vérification d'identité du manifeste exact :
python tools/materials/stage_realism_rgb_runtime.py --source .godot/realism-rgb-review-r4 --project .godot/material-compressed-review/<projet-isole-neuf>
```

Maçonnerie : mode opt-in plain_clay, UV métriques 0,4m avec phase indépendante déterministe par brique, projection métrique des faces et tangentes régénérées ; aucune modification de géométrie, joint, collision ou tint par défaut. Mode clay_chromatic ajoute teinte de cuisson corrélée et intensité par bloc, multiplicateurs décodés mesurés sur 576 cellules .8254–1.0909. La galerie expose 6 modes si la nouvelle bibliothèque exacte est présente, sinon 4. Mode 4 nouvelles sources, mode 5 terre cuite patinée (teinte artistique, microstructure minérale et dépôt de contact renforcé). Comparaison RTX3060 Forward+ 1280×720 : 13 captures, quatre vues pour chacun des modes 3/4/5 et retour pixel-identique. 645 briques/109 ébréchées, 19 012 triangles briques dans tous les cas. 73+33+18 contrôles Godot, 8 tests Python réussis. Démarrage galerie sans erreur. Un essai intermédiaire a échoué à cause d'une copie d'un script encore en cours d'édition ; la version finale réussit. Pas de warning de fuite dans la comparaison de lumière de référence ; celui du changement de profils lumineux antérieur reste non isolé.

Visuellement : les nouveaux bétons évitent les gros granulats artificiels mais sont encore trop uniformes ; terre cuite brute trop claire et orange, patine plus rouge et nuancée, détails de surface insuffisants. Pas de validation artistique définitive, benchmark, mobile ou promotion. Suite : variation de matière intra-brique plus crédible et jeux de sources réellement diversifiés, béton et salissures contextualisés, éclairage indirect et scène futuriste représentative. Rapport `docs/material-evidence/architecture-realism-mineral-sources-rtx3060.json`. Captures locales `.godot/material-compressed-review/game-runtime-linux-p5/.godot/realism-r4-patina-final/`.

## R5 — Sas industriel et humidité contextuelle

Nouvelle scène locale d'architecture futuriste industrielle : sas fermé, panneaux de service, grilles de ventilation physiques, luminaires, gaines, seuils, poteaux, cheminement et caniveau avec 72 barreaux. Détails et dimensions artistiques, non structurels. Les matériaux proviennent des deux bibliothèques de revue épinglées. L'ensemble reste un prototype statique, sans collisions ni gameplay.

- `mineral_joint_details.gd` construit un maillage combiné par mur avec joints de coffrage réellement en retrait (largeur 12 mm, profondeur 8 mm), chanfreins, poches coniques octogonales (rayon 14 mm, fond 14 mm). 24 panneaux et 48 poches dans le sas. UV métriques et tangentes, limites 256 panneaux/30 000 triangles par mur. Retours fermés mais T-junctions planaires, pas de certification watertight/collision. Pas de fissures arbitraires.
- `context_weathering.gd` et include shader : huit ancrages maximum, orientation verticale, zone de proximité du plan 10 cm, traînées descendantes effilées et irrégulières, atténuation selon empreinte écran ; projections au sol bornées. Dépôt humide atténuant au maximum la couleur diffuse de 28 % et la rugosité de 18 % relativement, sans modifier AO, métal, normales ni cartes sources. Paramètres optionnels, defaults inactifs ; ancrages monde statiques, pas de simulation de liquide.
- Sas : huit ancrages associés aux lèvres et équipements, hauteur maximale éclaboussures 42 cm. La géométrie, caméra et lumière sont strictement identiques dans les états sec/humide. 186 instances visuelles, 14 906 primitives visibles en vue large (compteur Godot, pas benchmark FPS).
- RTX3060 Forward+ 1280×720 : neuf captures, quatre comparaisons et retour sec pixel-identique. Fraction de pixels avec écart maximal par canal >2/255 : 2,15 %, 2,35 %, 1,25 %, 3,66 %. Effet discret et localisé, pas une mesure de réalisme. 19 + 60 + 73 + 18 contrôles passent ; galerie démarre sans erreur. Visuellement encore trop propre et synthétique : microstructure, salissures sèches, usure des panneaux métalliques, éclairage indirect et scène en mouvement à approfondir. Aucun changement de maître, ni merge dev, ni qualification mobile. Avertissement de fermeture des profils lumineux précédents non isolé.

Galerie locale préparée dans le projet isolé :

```sh
godot --path .godot/material-compressed-review/game-runtime-linux-p5 res://labs/material_lab/realism_industrial_gallery.tscn
```

Rapport `docs/material-evidence/industrial-context-weathering-rtx3060.json`. Captures locales `.godot/material-compressed-review/game-runtime-linux-p5/.godot/industrial-weathering-final/`.

## R3/R4/R5 — Usure des peintures, poussière et éclairage indirect du sas

Nouveau shader painted_metal_wear : usure irrégulière des arêtes métriques, substrat métallique aluminium approximatif, zones de rayures localisées, filtrage selon empreinte écran. Dix panneaux traités, largeur 16 mm et force 0,85. Cartes sources intactes. Dépôts secs optionnels : faces ascendantes et pieds de murs, variations monde 0,65/0,085 m, exclusion des passages et atténuation par humidité, diffuse et rugosité bornées. Pas de simulation physique ni mesure BRDF.

Profil desktop expérimental SDFGI (3 cascades, cellule 15 cm) et SSR (64 pas), indépendant des matériaux. Le rendu reste trop sombre malgré le rééquilibrage ambiant. Pas de mesure causale du GI seul ni de benchmark. L'ancien avertissement de fermeture avec les sondes de réflexion reste ouvert.

RTX3060 Forward+ 1280×720 : 13 captures vérifiées, comparaison sec/usure+poussière/usure avec GI et retour sec pixel-identique. 226 contrôles réussis. Galerie enrichie : 3 états, 5 angles, contrôle indépendant de l'éclairage indirect. Démarrage sans erreur ; pas de test automatisé des boutons. Le rendu reste synthétique. Pas de qualification mobile, gameplay ou promotion de maître.

Rapport : docs/material-evidence/industrial-wear-dust-bounce-rtx3060.json. Captures locales : .godot/material-compressed-review/game-runtime-linux-p5/.godot/industrial-wear-balanced/. Suite : comparaison en mouvement, coût GPU, éclairage et matière moins uniforme.

## R6/R7 — Sas industriel parcourable avec le contrôleur FPS

Le chantier ne se limite plus à des vues fixes : `industrial_playable.tscn` utilise le véritable FpsController, LocalFpsInput, PlayerHud et PauseMenu du jeu dans le projet de revue local. Les effets d'humidité, de poussière et d'usure sont combinés. 49 volumes de collision primitifs, répartis en deux corps statiques, correspondent à 116 volumes visuels authentifiés (17 tests). Les collisions de grilles et formes arrondies sont simplifiées ; une limite invisible maintient le joueur dans la cour. Aucun changement des contrôleurs ni des collisions du jeu existant.

F6 : profil indirect desktop SDFGI/SSR ; F7 : ATH ; F8 : comparaison propre/vieilli sur les 186 meshes existants, sans reconstruire ni déplacer les collisions. Les deux ensembles de matériaux sont préparés et vérifiés avant activation. Le profil de référence reste par défaut (GI désactivé). Scène locale uniquement, textures de revue non publiées.

```sh
godot --path .godot/material-compressed-review/game-runtime-linux-p5 res://labs/material_lab/industrial_playable.tscn
```

Qualification RTX3060 : six trajets automatisés du vrai joueur, 295 ticks de déplacement, passage de la grille, seuil et collision de porte fermée. Six captures vérifiées, comparaison avant/après sur place, retour pixel-identique, géométrie et collisions conservées. Les commandes de bascule sont testées via API, pas par injection de touches. Aucun test de combat ou de réseau.

Benchmark séparé en caméra mobile à hauteur des yeux, Forward+ 1280×720, 240 images par profil, VSync désactivée. Temps GPU viewport p50/p95 : propre 1,740/1,932 ms ; effets combinés 1,841/2,023 ms ; effets + profil indirect 2,837/4,776 ms. Les résultats décrivent ce petit environnement, pas les performances du jeu complet. Éclairage indirect reste expérimental, trop sombre et plus coûteux ; aucune qualification mobile ni longue durée. Les contrôles statiques après stabilisation ne prouvent pas l'absence de scintillement en mouvement.

Rapport : `docs/material-evidence/industrial-playable-walk-rtx3060.json`. Captures locales : `.godot/material-compressed-review/game-runtime-linux-p5/.godot/industrial-playable-toggle/` et `.godot/material-compressed-review/game-runtime-linux-p5/.godot/industrial-walk-first/`. La matière reste visuellement trop uniforme ; prochaine priorité : résultats artistiques à hauteur du joueur (sources et lumière), pas accumulation de micro-prototypes. Aucun maître promu ni merge dev.

## R7 — Profil artistique V2 dans le sas FPS

Révision visible du sas jouable, sans changer les sources épinglées ni le contrôleur. `industrial_art_direction.gd` applique dix finitions de peinture différenciées (gris-vert des portes, gris-bronze des armoires), variations cohérentes de couleur/rugosité et microstructure, éraflures et frottement bas localisé. `industrial_surface_finish.gd` et include shader : paramètres optionnels, anciennes valeurs inchangées par défaut, pas de lectures supplémentaires de cartes. La poussière et l'humidité précédentes restent. Seize maillages minéraux utilisent une palette plus chaude et un microrelief renforcé, sans modifier les textures maîtres. Trente-huit détails visuels peu épais ajoutent raidisseurs, jonctions, plaques d'identification, fixations et marquage de circulation, sans modifier les volumes de collision.

`industrial_art_lighting.gd` : soleil plus chaud, deux spots descendants aux emplacements réels des luminaires (x ±2,035 m), deux remplissages diffus localisés représentant approximativement le rebond de lumière, restauration exacte des paramètres initiaux. Aucun changement de projet, GI physique, sonde de réflexion ni nouveau scan. L'éclairage est une approximation artistique.

Le profil V2 est actif au lancement de la scène FPS locale. F9 bascule vers la V1 puis revient à la V2 ; F8 revient à la V1 pour comparer propre/vieilli ; F6 revient à la V1 pour comparer le profil GI expérimental ; F7 masque l'ATH. Les états sont exclusifs, et les 186 meshes précédents conservent leurs collisions. La comparaison vérifiée utilise l'API de bascule et non l'injection clavier.

RTX3060, Forward+, 1280×720 : sept captures du vrai FPS (trois comparaisons et retour initial pixel-identique), six trajets et 295 ticks de déplacement, 49 collisions et porte fermée toujours valides. 174 contrôles ciblés passent. Benchmark caméra séparé : 480 images par état ; GPU viewport p50/p95 V1 vieillie 1,844/2,206 ms, V2 2,229/2,677 ms, +20,9 % médiane. Le profil combine matériaux, éclairage et détails géométriques ; pas de mesure causale de chaque composant ni de benchmark du jeu complet. Deux essais intermédiaires corrigés (coordonnées des luminaires, affectation de tableau typé). Captures finales sans erreur runtime.

Le rendu est moins uniforme et les assemblages plus lisibles, mais il reste un prototype, non photoréaliste. Pas de nouvelle source, qualification mobile, production ni résolution du précédent avertissement de sonde de réflexion. Rapport : `docs/material-evidence/industrial-art-v2-playable-rtx3060.json`. Captures locales : `.godot/material-compressed-review/game-runtime-linux-p5/.godot/industrial-playable-art-corrected/` (compare-0/1/2.jpg) et `.godot/material-compressed-review/game-runtime-linux-p5/.godot/industrial-walk-art-v2-final/`.

```sh
godot --path .godot/material-compressed-review/game-runtime-linux-p5 res://labs/material_lab/industrial_playable.tscn
```

## C1 — Directeur d'éclairage cinématographique

Nouveau chantier transversal indépendant des matériaux : voir `docs/CINEMATIC_LIGHTING_ROADMAP.md`. Analyse REA-Game et références publiques, trois ambiances originales, transitions et exposition spatiale, ciel physique et brouillard Forward+. F10 dans le sas FPS. 88 contrôles, six trajets, sept captures, 960 images benchmark séparé. RTX3060 p50 GPU Art V2 2,193 ms / couvert C1 2,551 ms. Le profil reste optionnel ; aucune promotion de matériau ni merge dev. Les pistes propriétaires DS2 restent non transférées.
