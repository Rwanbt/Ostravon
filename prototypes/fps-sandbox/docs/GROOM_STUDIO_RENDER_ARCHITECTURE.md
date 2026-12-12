# Groom Studio — architecture de rendu révisée (12 décembre 2026)

## Décision de travail
Le master anatomique H0/H1 et les références H2 sont conservés. H2 reste partiel : sur 98 304 fibres la couverture frontale dense est élevée pour les trois profils, mais le rendu n'est pas photoréaliste (forme, répartition, pointes, auto-ombrage). La saturation du volume optique 4C historique (38,47 % de masse) est un défaut connu, pas une raison de poursuivre indéfiniment les variantes de tubes. La séquence strictement H2 puis H3 est remplacée par des travaux coordonnés de référence visuelle, rendu et simulation. Le renderer historique reste le défaut et l'oracle de régression; aucun changement de production ni fusion automatique.

## Veille et conséquences concrètes

| Référence publique | Enseignement / décision |
|---|---|
| [Epic Groom scalability](https://dev.epicgames.com/documentation/en-us/unreal-engine/groom-scalability-and-performance-with-unreal-engine), [physics](https://dev.epicgames.com/documentation/unreal-engine/hair-physics-in-unreal-engine---overview) | Séparer simulation de guides, interpolation, visibilité, éclairage, composition et LOD; budget écran, non nombre de triangles seul. |
| [Epic hair cards](https://dev.epicgames.com/documentation/en-us/unreal-engine/creating-hair-cards-and-lods-using-hair-card-generator), [textures](https://dev.epicgames.com/documentation/en-us/unreal-engine/generating-groom-textures-in-unreal-engine) | Bakes multicouches de couverture, profondeur et tangentes pour le LOD moyen/loin. Référence méthodologique, pas de dépendance UE. |
| [AMD TressFX](https://gpuopen.com/tressfx/), [releases](https://github.com/GPUOpen-Effects/TressFX/releases) | Simulation GPU, rubans et transparence OIT; réutiliser seulement après validation technique et licence. |
| [TressFX-Godot, commit a5cc2b1](https://github.com/ismailivanov/TressFX-Godot/tree/a5cc2b133370154723ce97f6dbfd3b4b9815a3fd) | Port natif MIT, mais ni OIT ShortCut ni deep shadow maps dans le port étudié. Voir audit G0/G1 et test réel ci-dessous. |
| [Bhokare et al., Hair Mesh Rendering, SIGGRAPH 2024](https://www.cemyuksel.com/research/hairmesh_rendering/) | Courbes compactes et génération GPU; recherche, pas une bibliothèque réutilisable présumée. |
| [Huang et al., EGSR 2025, Hair LOD](https://kuiwuchn.github.io/hairlod.html) | Agrégation selon largeur écran et modèle optique; vérifier couverture et énergie au LOD sans gonfler le diamètre physique master. |
| [MachineGames, SIGGRAPH 2025](https://advances.realtimerendering.com/s2025/) | Rendu spécialisé des cheveux en jeu; mesurer d'abord les coûts avant d'écrire un rasterizer compute. |
| [Hsu et al., physically guided interpolation](https://graphics.cs.utah.edu/research/projects/physically-guided-hair-interpolation/) | Interpolation respectant la physique pour éviter les zigzags des cheveux courbés. |
| [Curly-Cue](https://www.cs.yale.edu/homes/wu-haomiao/publication/curlyCue.html), [Lifted Curls](https://www.tkim.graphics/LIFTED/) | Géométrie et simulation adaptées aux boucles : préserver phase, tours, longueur et courbure au repos. |
| [Blender interpolate curves](https://docs.blender.org/manual/en/dev/modeling/geometry_nodes/hair/generation/interpolate_hair_curves.html), [Principled Hair](https://docs.blender.org/manual/fr/5.4/render/shader_nodes/shader/hair_principled.html), [PBRT Hair](https://pbr-book.org/4ed/Reflection_Models/Scattering_from_Hair), [Deep Opacity Maps](https://www.cemyuksel.com/research/deepopacity/) | Oracle indépendant Cycles à géométrie/caméra/lumière comparables et références photographiques; distinguer défaut de coiffage et défaut de shading. |
| [Godot MultiMesh](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html), [RenderingDevice](https://docs.godotengine.org/en/stable/classes/class_renderingdevice.html), [compute](https://docs.godotengine.org/en/stable/tutorials/shaders/compute_shaders.html), [compositor](https://docs.godotengine.org/en/stable/tutorials/rendering/compositor.html), [limitations](https://docs.godotengine.org/en/4.7/tutorials/3d/3d_rendering_limitations.html) | Prototyper avec MultiMesh et shader de sommets; compute et transparence spécialisée seulement si le profilage les justifie. Forward+/Mobile à qualifier séparément; fallback cartes. |

## Expérience A — rubans GPU propres à Ostravon
`scalp_gpu_ribbon_preview.gd` encode les positions exactes et l'arc normalisé dans une texture RGBA32F. MultiMesh regroupe les fibres par nombre de nœuds, partage une bande indexée et transporte offset, rayon, teinte, ID. Le shader reconstruit les rubans face caméra à partir des nœuds, sans repères transportés sur CPU. Les rayons physiques, variation de largeur et teinte sont conservés; pas de raccourcissement terminal de la référence historique. Optique commune et éclairage cylindrique approximé. Pas de nouvelle dépendance. Bornes, ID, positions, arc, déterminisme et refus explicite des pins/non-valides sont testés. Pas d'animation, de motion vectors, de LOD ni d'OIT validés. Candidat isolé, pas intégré à l'UI.

Comparaison sur RTX 3060, Forward+, profils 0 et 9, 18 432 fibres, 12 cm, rayon nominal 40 µm, mêmes courbes, couleurs, backing, volume et caméra. Référence tubes mode 0, non mode 7. Ombres désactivées sur les deux; ruban opaque. Quatre vues 798×571 à spatial 200 % / MSAA4; timings à résolution native MSAA4, orbite ±25°, chauffe 16, 2 répétitions contrebalancées caché/tubes/rubans puis ordre inverse, 60 mesures par condition, pas de readback pendant les mesures. Coût marginal = différence des médianes de chaque répétition puis médiane des deux.

| Mesure | 4C tubes | 4C rubans | Lisse tubes | Lisse rubans |
|---|---:|---:|---:|---:|
| Assemblage (ms) | 7412,717 | 673,763 | 2281,799 | 354,954 |
| Triangles | 2211840 | 1511424 | 1658880 | 552960 |
| Données brutes (octets) | 100859904 | 13565952 | 76529664 | 5898240 |
| GPU total médian (ms) | 1,791 | 1,829 | 1,842 | 1,4845 |
| GPU marginal (ms) | 1,4415 | 1,4795 | 1,4945 | 1,137 |
| Couverture frontale dense (majorité pixels, %) | 54,79 | 68,96 | 13,39 | 21,05 |
| Couverture dos (%) | 67,42 | 86,57 | 93,18 | 96,10 |

4C : 42 nœuds originaux au lieu de 21 (774144 nœuds), 11× assemblage, −86,55 % données brutes, −31,67 % triangles; vertices logiques +33,33 %. Lisse : 6,43× assemblage, −92,29 % données brutes, −23,92 % coût GPU marginal. Données brutes = arrays ArrayMesh vs texture et données instances, pas la VRAM pilote ni le coût du cache commun. Le probe construit encore les tubes d'abord, donc ce n'est pas une accélération bout en bout de l'éditeur. La génération/clump 4C prend encore environ 8,5 s. Couverture améliorée notamment du fait de la projection face caméra et de la conservation des nœuds; pas une preuve d'opacité physique, de réalisme ou de FPS en foule. Défauts visibles : raie/densité irrégulière, implantation et pointes, silhouette 4C compacte. Pas de validation du nouveau master 98 304 fibres.

88 assertions GPU, 720 mesures GPU et 48 captures; les 24 PNG 4C reproduits sont identiques au premier rendu. Tests CPU 37/37, export 654/654, shader avancé 98978/98978, Studio avancé 36/36, optique 20/20, layered 20/20. Le test ancien des uniforms inspectait seulement le wrapper shader alors que les déclarations sont dans l'include; correction du test pour inspecter les deux et vérifier l'include, sans affaiblir les assertions. Import Godot et diff check OK.

## Expérience B — port natif TressFX-Godot
Le port a déjà été étudié en G0/G1 (voir GROOM_STUDIO_G0_G1.md). Échec précédent de conservation de longueur en mouvement sous gravité; la présente expérience ne le résout pas. Le port exige 4/8/16/32/64 nœuds et ajoute du padding même pour un nombre aligné, dupliquant la dernière fibre. Pas de Compatibilité, Mobile non qualifié, pas d'OIT ni de deep shadow maps; pas d'API de reset in-memory des courbes identifiée. Aucun addon/binaire installé dans le projet commun.

Export TFX v4 borné et atomique (`tools/human/groom/tressfx_groom_export.gd`), ID triés, mètres body-local, resampling arc uniforme, racines et pointes préservées, deux premiers nœuds fixes; UV zéro explicitement si absents; pins refusés, pas de largeur individuelle exportée. Test 654/654. 18432 × 64 points : 19021984 octets, longueur source 2136,316567 m, export 2020,982987 m (−5,40 %, max individuel 5,62 %), écart max same-arc 0,640 mm; deuxième ancre décalée de 1,007 mm au maximum.

Clone isolé antérieur a5cc2b1, binaire debug SHA256 2c6d5850a2c162aff3923fe5372d6aca0387c37dfab9dc65be062c950fb5fdc4 (build non reproduit). 18496 fibres runtime avec 64 doublons padding. 60 frames gravité/vent zéro : dérive max depuis export 65,95 nm; racines fixes zéro, erreur relative max de segment 6,96e-7. C'est uniquement une preuve d'interop et stabilité au repos, sans corps, collision, mouvement ni parité optique. Viewport réellement 1720×1654; CPU submit p50 0,053 ms, wall 24,155 ms, non comparable au probe A et pas un temps GPU. Ne pas adopter le port maintenant.

## Critères et étapes révisés
1. Oracle visuel indépendant : export exact des courbes/largeurs/IDs/pins à Blender/Cycles, même caméra, même éclairage, 1/3A/4C et références photo licenciées; corriger la silhouette source, densité et pointes avant d'attribuer ces défauts au shader.
2. Séparer cache source et construction du mesh, puis mode ruban GPU opt-in dans le Studio qui ne construit pas les tubes. Conservation des pins/IDs, coût complet (CPU, mémoire, GPU), test master et tailles écran représentatives. Ne pas changer le défaut avant qualification.
3. En parallèle H2/H3 : couverture subpixel et stabilité temporelle, auto-ombrage cohérent, LOD écran proche/moyen/loin avec cartes et mipmaps conservant la couverture. Évaluer transparence/OIT/compute seulement si le coût ou le défaut observé le justifie. Référence master physique inchangée.
4. H4 : solver de guides, interpolation conservant les boucles, validation mouvement/longueur/pins/collisions sur oracle CPU et candidats GPU natifs; ne pas assimiler repos stable à simulation valide.
5. H5 : scènes de jeu représentatives 1/5/20/50 personnages, taille écran et résolution fixes, CPU/GPU P50/P95/P99, VRAM et frame time; budgets du jeu réel, autres plateformes et fallback. Pas de promesse de FPS.
Règle d'arrêt : une hypothèse et une comparaison bornée par itération; conserver les variantes utiles et leurs échecs, poursuivre si le gain est significatif et les régressions explicites. Ne pas refaire toute la matrice master à chaque micro-changement. H2 reste partiel, H3 architecture en cours.

## Reproduction
Depuis le projet Godot :
```sh
OSTRAVON_HUMAN_CAPTURE_DIR=/absolute/new/capture godot --path . --rendering-method forward_plus --script res://tests/human_groom_gpu_ribbon_probe.gd -- --profile=9 --export-tfx
# profil 0 pour lisse ; --master existe mais non qualifié
godot --headless --path . --script res://tests/human_groom_gpu_ribbon_test.gd
godot --headless --path . --script res://tests/human_groom_tressfx_export_test.gd
```
Native : copier le probe standalone dans probe/ du clone isolé épinglé, puis :
```sh
godot --path /absolute/isolated/clone --rendering-method forward_plus --fixed-fps 60 --resolution 640x480 --script res://probe/probe_tressfx_groom_export.gd -- --tfx=/absolute/source-64.tfx --frames=60 --gravity=0 --view=front --capture-prefix=/absolute/new
```
Artefacts locaux ignorés : build/human/groom-backend-audit/{ribbon-4c-final,ribbon-straight,tfx-4c,ribbon-4c}/ (chemin relatif à la racine du dépôt). Sources et tests versionnés, captures et binaires non versionnés.
