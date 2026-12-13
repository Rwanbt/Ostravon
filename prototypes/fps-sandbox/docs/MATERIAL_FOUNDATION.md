# Fondation matériaux et shaders — P0.7.5-C

> Historical baseline: the CC0 master library described below has been superseded by the original-material direction. Current implementation and limits: [ORIGINAL_MATERIAL_PIPELINE.md](ORIGINAL_MATERIAL_PIPELINE.md). Historical benchmarks do not qualify the new original candidates.

**Statut : proposition / prototype implémenté partiellement ; aucune approbation d'architecture implicite.**
Base : origin/dev 7de28ab, Godot 4.7.2 Forward+. Issue #68.

## Audit et cartographie

- CombatSurface possède 23 identifiants historiques, friction, restitution, couleur de secours, rugosité, métal, cue, pitch, intensité de particules. Les couples traction/vitesse sont distincts des coefficients de PhysicsMaterial. Ne pas les déduire d'une texture.
- World Physics Lab, projectiles, locomotion et impacts utilisent les familles existantes et la métadonnée combat_surface. Les sons de pas utilisent RecordedAudio.footstep_bank ; les cues et marques d'impact restent aux systèmes d'origine.
- LabAcousticMaterial est propriétaire des profils acoustiques, avec réflexion de pression, coupure en Hz et fraction de l'énergie réfléchie diffusée. Les modèles et tests d'occlusion restent indépendants des shaders. Aucun matériau PBR ne permet de déduire une transmission ou absorption acoustique calibrée.
- Les matériaux des scènes de référence sont majoritairement natifs ; les shaders de peau/yeux/cheveux appartiennent à leur pipeline dédié. Ne pas les remplacer. L'expérience d'environnement E0.1, documentée dans le vault, n'est pas présente dans la base de travail ; ses principes de projection et non-régression sont réutilisés, pas ses fichiers non disponibles.
- Aucune Asset Factory générique n'a été identifiée dans les chemins suivis de cette base. tools/human est spécifique au personnage. L'intégration à l'outil existant reste à vérifier ; les deux scripts CLI ci-dessous ne sont pas une application concurrente.
- Profils du lab locaux uniquement : aucun réglage joueur ou scène de référence écrasé.
- Baseline avant modification : import headless 26,27 s, RSS 1 299 212 kB ; World Physics 60/60 (47,47 s, RSS 292 292 kB) ; Acoustic Materials 16/16 (0,97 s, RSS 131 500 kB). Ce ne sont pas des mesures GPU ni des objectifs de budget.

## RFC : séparation des responsabilités

MaterialCatalog lit assets/materials/catalog.json (schéma 1, ID snake_case stable, famille, surface canonique, taille d'une répétition en mètres, source ou native, exclusifs). Échelle positive finie de 0,01 à 100 m ; références validées auprès des deux propriétaires historiques ; entrée en copie défensive, chargement atomique, doublons et versions inconnues refusés. Migration future : ajouter une version explicite et un migrateur, ne jamais renommer silencieusement les IDs.

CombatSurface reste propriétaire de la friction/restitution (coefficients normalisés), traction/vitesse (multiplicateurs), cue/pitch/particules. LabAcousticMaterial reste propriétaire du Vector3 de réflexion, cutoff Hz, diffusion. MaterialCatalog ne charge aucune ressource graphique. Pour associer un objet du monde, résoudre catalog.surface(id) puis utiliser CombatSurface.META et CombatSurface.physics_material(surface) à la création du corps ; ne pas déduire la collision des propriétés visuelles. Les matériaux graphiques ne sont pas des identifiants balistiques.

MaterialVisuals est l'adaptateur client : charge à la demande une ressource native, crée une copie de variante sans modifier le maître. Les ressources et shaders graphiques de la fondation sont exclus du pack serveur. Le catalogue logique est inclus. Le pack serveur a été exporté et chargé depuis un répertoire extérieur au projet : 17 IDs disponibles, ressource béton et shader humide absents.

Réservé, non consommé : densité, résistance mécanique, pénétration/destruction par matériau, absorption/transmission physiques calibrées, ressources associées, hauteur/déplacement, SSS. Pas de changement des systèmes balistiques existants.

## Veille et choix proposé

| Solution | Qualité/cohérence | Automatisation, coût et licence | Usage |
|---|---|---|---|
| Poly Haven | scans PBR, échelle documentée ; à contrôler visuellement | API, CC0 pour assets, CPU/réseau, sources verrouillées | retenu pour les 14 textures de base |
| ambientCG | scans et procédural, cartes PBR | téléchargement/API, CC0 ; déjà expérimenté E0.1 | alternative |
| Blender | bake de géométrie et procédural contrôlables, seamless via coordonnées périodiques | Python/CLI, déjà installé, GPL pour l'outil ; vérifier chaque entrée | matériaux propres et masques, non encore qualifiés ici |
| Material Maker | graphe procédural, répétition contrôlée, export de cartes | CLI, projet MIT ; tester coût GPU et version | option, pas d'installation nécessaire pour ce lot |
| ComfyUI + CHORD | reconstruction PBR depuis image, estimée et non mesurée | modèle et workflow à qualifier (licence exacte des poids, VRAM, canaux et seamless) | candidat, pas de poids téléchargés |
| StableMaterials | synthèse de cartes corrélées, risque de coutures et incohérences physiques | licence OpenRAIL du modèle à examiner, besoin GPU non mesuré | réserve |
| Patina / services distants | reconstruction possible, dépendance au service | licence de sortie, confidentialité, coût et reproductibilité à vérifier | non retenu |

Le choix minimal testé est acquisition CC0 + ressources natives + outils stdlib. Pas d'affirmation de benchmark IA non réalisé. La licence GPL/MIT d'un logiciel ne couvre pas automatiquement tous les modèles, textures ou entrées. Pour chaque génération future, enregistrer modèle/commit, licence, workflow, seed, prompt, cartes d'entrée, empreintes et autorisation de redistribution. Sources : https://polyhaven.com/license ; https://polyhaven.com/api ; https://docs.ambientcg.com/license/ ; https://docs.godotengine.org/en/stable/classes/class_ormmaterial3d.html ; https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html ; https://github.com/RodZill4/material-maker ; https://www.materialmaker.org/ ; https://github.com/ubisoft/ubisoft-laforge-CHORD ; https://huggingface.co/stablematerials/stablematerials .

## Standards PBR proposés

- Bibliothèque : assets/materials/library/<id>/ ; albedo.jpg (sRGB), normal.png (+Y OpenGL, données linéaires), orm.png (R occlusion, G rugosité, B métal ; données linéaires). Les cartes originales sont conservées et vérifiées SHA256/MD5/taille. Sources exactes : tools/materials/sources.json (CC0 1.0, URL par asset/carte).
- ORMMaterial3D natif : facteur rugosité et métal = 1 pour respecter la carte ; triplanaire monde en 1/m par défaut. Pour quad UV normalisé de 2 m : multiplier l'échelle par 2. Pour un mesh UV quelconque, respecter sa densité, ne pas appliquer un facteur arbitraire.
- 1 unité = 1 m. Densité = résolution / taille réelle de la répétition ; par exemple béton lisse 1024/2,08 ≈ 492 px/m, tôle 2048 px/m. La densité doit être choisie par catégorie et distance ; pas de valeur universelle.
- Profil source 1024 : compression VRAM Godot S3TC/BPTC, haute qualité couleur/ORM, normale deux canaux, mipmaps, aucun flip Y, aucun remap de canaux. L'original source reste distinct du cache importé. Texture repeat et filtrage mip/aniso.
- 512 : lointain/mobile ; 1024 : base actuelle ; 2048 : proximité et matériaux héros ; 4096 seulement sur preuve visuelle et budget. Génération et comparaison des autres résolutions non encore réalisées. Ne pas assimiler le réglage qualité du lab à une résolution de texture.
- Variantes : facteur UV, normal strength, teinte, AO et humidité graphique, sans dupliquer les images. Pour masters natifs, les options sans carte sont désactivées. JSON versionné avec paramètres effectifs, à réviser avant import dans une scène.
- Seamless : sources destinées à être répétées, vérifier coutures et densité sur plan et géométrie, pas de preuve automatisée complète de continuité à ce stade. Trim sheets pour architecture et arrays pour terrain seulement après validation de la géométrie, des mips/padding et de la taille des batches. Les atlas imposent padding et UV spécifiques.

## Catalogue initial

14 maîtres PBR : béton lisse/brut, brique, asphalte, tôle, métal oxydé, chêne, denim, caoutchouc, terre sèche, gravier, roche, sable, sol herbeux.
3 masters natifs : polymère, verre transparent, panneau émissif. Paramètres provisoires, pas de prétention à une reconstruction photographique. Voir catalog.json pour ID et surface, sources.json pour provenance. Tous ont été chargés et rendus dans le lab.

## Shaders, lab et limites

Référence native ORMMaterial3D / StandardMaterial3D. Un shader humide spécialisé pour UV planaire uniquement assombrit les diélectriques et réduit progressivement la rugosité, sans modifier friction ou acoustique. Il n'est pas une simulation de flaques, eau ou humidité physique. Verre alpha et émission natifs, attention au tri transparent/overdraw et aux réflexions sans environnement détaillé. Usure, masques de peinture, micro/macro blending, trim sheets, végétation animée/alpha scissor et LOD, couches de terrain, humidité localisée et eau restent à implémenter et qualifier ; ne pas les présenter comme livrés.

Le lab autonome compare deux stages de géométrie/éclairage identiques dans des mondes distincts. Sphère, quad, bloc, module ; six éclairages ; quatre profils (échelle rendu/MSAA/ombres), répétition, normales, AO, teinte, distance, aperçu RGB/ORM décomposé, humidité planaire, export JSON volontaire dans user://material_lab. Le menu principal conserve ses autres entrées. En headless, aucune valeur GPU simulée. La géométrie et les textures de référence n'ont pas été modifiées.

## Reproduction et intégration

Depuis prototypes/fps-sandbox :
```sh
python3 tools/materials/sync_materials.py           # validation hors ligne
python3 tools/materials/sync_materials.py --fetch   # téléchargement manquants et génération
godot --headless --path . --editor --import
python3 tools/materials/configure_imports.py --apply
godot --headless --path . --editor --import
python3 tools/materials/configure_imports.py        # vérification politique
godot --headless --path . --fixed-fps 60 --script res://tests/material_catalog_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/material_visuals_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/material_lab_test.gd
godot --path . --rendering-method forward_plus --script res://tests/material_render_probe.gd
```
Le probe graphique produit captures et JSON dans .godot/material-proof (ignoré). Le serveur Linux s'exporte avec le preset Linux Server. Ne pas lancer le probe graphique en headless ; utiliser des répertoires XDG isolés pour éviter tout changement des préférences. CLI : pas de nouvelle dépendance. Pour intégrer une création Blender/IA, il faut encore un adaptateur local source+licence distinct de l'acquisition Poly Haven.

## Mesures et qualification

Résultats bruts : material-evidence/rtx3060-linux-forward-plus.json. RTX 3060, Linux Vulkan Forward+, fenêtre effective 1600x900, sous-vue 394x467, 24 frames de chauffe, 45 mesures par condition. Rendu simple, deux draw calls visibles par vue ; mémoire GPU moteur 173,7 à 202,6 Mio, allocation RAM moteur 97,3 à 97,5 Mio. Frame p50 16,63–16,67 ms ; p95 17,32–17,86 ms ; p99 17,998–18,362 ms. Ces données ne sont ni la VRAM totale ni le RSS du processus. Cadence proche de 60 Hz malgré disable-vsync ; pas de débit maximal établi. Autres processus GPU actifs ; aucune extrapolation à un monde ouvert, à 1080p plein écran ou à la RTX 4070. Une première passe a montré un pic de 174,7 ms lors d'un changement de qualité ; cause non isolée (pipeline, concurrence ou compositor). Mesures de chargement graphique, compteurs de pipelines, stress terrain/architecture, comparatif résolution et détails restent ouverts. Les six éclairages sont manipulables ; seules captures du catalogue sous soleil et cas humide industriel ont été produites.

Qualification Windows et RTX 4070 non exécutée. macOS : évaluer backend et format de compression sur machine réelle. Android/iOS : prévoir Mobile, ETC2/ASTC, 512/1K, baisse du nombre de samples et de couches, test appareil et budgets mesurés. Pas de garantie multiplateforme à ce stade.

## Revue et livraison

Issue #68 ouverte ; branche feat/material-shader-foundation locale. Aucun merge, commit ou push du code sans validation. Le diff dépasse la taille PR recommandée ; plan de revue séquentielle : (1) catalogue/logique, (2) pipeline et masters, (3) adaptateur/shader, (4) lab et accès, (5) preuves/qualification. Chaque découpe devra garder un état construisible. Ne pas fermer #68 avant les critères complets. Voir résultats des tests et handoff.

### Régression headless

85/85 suites, 32 255 assertions réussies, 0 échec. Le runner global a atteint son timeout externe de 240 s après 79 suites (31 889 assertions) ; les six restantes ont été exécutées individuellement avec les mêmes arguments et un user:// isolé, toutes réussies (366 assertions). Les probes réseau multiprocessus ne sont pas inclus. Les tests de catalogue ont aussi été relancés après restriction de l'API gameplay aux propriétés non graphiques (82/82). Vérification des 42 sidecars et empreintes des 14 sets réussie. Export PCK Linux Server et probe indépendant réussis. Aucune qualification de build ou runtime Windows effectuée.
