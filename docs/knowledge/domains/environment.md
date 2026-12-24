# Environnement, terrain et forêt — fiche connaissance

## Connaissances essentielles

- **Road to Vostok (Godot 4.6.1) — étude historique, aucun runtime.** Trois
  cartes de 600 × 600 m chargées par scène sans streaming ; terrain = maillage
  de 15 693 sommets / 30 857 triangles (pas un heightmap), splat 4 canaux dans
  les couleurs de sommets ; herbe 44 triangles, 5 touffes par face, fondu 80 m
  et couleur lointaine à 40 m ; arbres optimisés de 412 à 8 296 triangles selon
  l'espèce ; 4 376 / 5 789 / 4 712 arbres visuels par carte, chacun avec un
  **billboard enfant de 4 triangles** apparaissant vers 70–80 m ; ombres,
  collisions et obstructions fusionnées (8, 32, 14–16 triangles par arbre) ;
  **MultiMesh par lots : 600–813 nœuds, 46 019–60 579 instances, cellules de
  50 m** (surtout herbe/buissons denses) ; 512 matériaux partagent un shader
  standard ; 1 110 textures (2,3 Go, BC1/3/5/7, 76 en 4096) ; fusion statique
  par matériau et collisionneurs fusionnés par surface (cuits en éditeur, pas
  dynamiques). **Absences constatées** : pas d'occlusion culling dynamique, pas
  de GI temps réel, pas de sondes de réflexion, pas de streaming de cellules,
  pas de compression de maillage visible, arbres individuels plutôt qu'instanciés
  GPU. **Aucun FPS ni budget mesuré** ; valeurs descriptives d'un build, pas
  des cibles. `REA-VERIFIED_LOCAL` (inventaire historique).
- **Terrain3D (source-first épinglé `69699ff`)** : clipmap, LOD de terrain et
  résidence des collisions séparée ; aucune exécution ni mesure. Utile pour
  comprendre les réglages Godot, pas pour conclure des performances.
  `REA-PUBLIC`/source-first. Ostravon utilise déjà Terrain3D 1.1.0 dans le World
  Lab V0.2 (`OST-DOC`).
- **Streaming/LOD : noms et structures, pas de nombres.** GTA V expose six
  paliers (`hd`, `lod`, `orphanhd`, `slod1..4`), des compteurs de mémoire de
  streaming et une arborescence extérieur/intérieur (copie repack
  **provisoire**, index RPF chiffrés) ; Death Stranding 2 expose chaînes LOD,
  imposteurs, streaming de textures, culling de décals (installation émulée,
  droits bloqués) ; SOTF déclare billboards/HLOD/LodSettings et fusion de
  colliders ; Valheim décrit `ZoneSystem`/zones actives et court-circuite le
  support hors zone active. `REA-DECLARED` / `REA-CONFIRMED` selon cas ;
  aucune valeur de distance/budget.
- **Références distantes utiles (source-first ciblé)** : Terrain3D (clipmap,
  LOD, collisions), FastNoise2 (champs procéduraux SIMD), meshoptimizer
  (réordonnancement de sommets, simplification quadrique, LOD), Godot Engine
  (sélection renderer clustered/mobile, sous-passes, observabilité),
  Godot Voxel Tools (priorité de streaming, backpressure des tâches de
  maillage), Luanti/OpenMW (cycles de chunks, préchargement prédictif),
  `research/systems/world-simulation/ecological-placement-and-delayed-growth.md`
  (placement écologique et croissance différée), `remote-streaming-and-ecology.md`,
  `simulation-resolution-and-residency.md`. Aucun de ces dossiers ne mesure un
  scénario Godot complet.
- **Ce que les REA ne disent pas** : aucune densité forestière optimale, aucun
  budget CPU/GPU, aucune efficacité comparée MultiMesh vs individuel dans
  Godot 4.7, aucune validation d'occlusion ou de streaming pour Ostravon.

## Sources exactes

- `REA-Game:games/road-to-vostok/analysis/03-assets-terrain-rendering.md`,
  `05-performance-and-authoring.md`, `02-architecture-and-persistence.md`,
  `08-claim-summary.md`, `09-historical-evidence-recovery.md`.
- `REA-Game:games/gta-v/analysis/03-world-streaming-and-weather.md` ;
  `REA-Game:games/death-stranding-2/analysis/09-rendering-lighting-materials.md`,
  `10-world-map-and-climate.md` ;
  `REA-Game:games/sons-of-the-forest/analysis/16-reusable-mechanisms.md` (M13),
  `12-tree-harvest-architecture.md` (surfaces LOD) ;
  `REA-Game:games/valheim/analysis/13-coverage-and-closure.md` (U15).
- `REA-Game:research/reference-games/terrain3d/analysis/01-systems.md` ;
  `godot-engine/analysis/01-systems.md` ; `fastnoise2/analysis/01-systems.md` ;
  `meshoptimizer/analysis/01-systems.md` ; `godot-voxel-tools/` ;
  `luanti/analysis/01-systems.md` ; `openmw/analysis/01-systems.md`.
- `REA-Game:research/systems/world-simulation/ecological-placement-and-delayed-growth.md`,
  `remote-streaming-and-ecology.md`, `simulation-resolution-and-residency.md`,
  `terrain-and-systemic-state.md` ; `research/reference-games/eco/`.

## Limites

- Aucune mesure de FPS, de temps CPU/GPU, de mémoire, de draw calls ou
  d'occupation de chunks dans **aucun** dossier REA.
- Road to Vostok : étude historique agrégée (pas de re-vérification
  indépendante), aucune permission de réutilisation des assets, aucune mesure
  du frame time ; certains choix (scènes sans streaming, arbres individuels)
  sont des contraintes de ce projet, pas des recommandations.
- GTA V : copie repack sous override, résultats provisoires, noms seulement.
- Death Stranding 2 : noms seulement, autorité bloquée.
- Les références distantes sont des plages de source épinglées ciblées, sans
  build ni exécution ; leurs principes ne sont pas des garanties de performance.

## Implications pour Ostravon

État actuel (`dev` `a8121a8` + worktree local `exp/construction-p016` pour
contexte, `OST-CODE`/`OST-DOC`) :

- `labs/world_lab_v02/` : terrain Terrain3D 1.1.0 (heightmap 512×512 à 1 m,
  4 régions de 256 m, 3 textures PBR, collision `FullGame` pilotée par le
  joueur) ; végétation en bosquets avec 3 silhouettes ; manifeste V0.2 :
  **380 pins décoratifs en MultiMesh (3 variantes), 6 `timber` complets,
  40 pierres (36 colliders boîtes, 4 petits traversables), 8 souches,
  12 grumes, 12 dépôts** ; outil `terrain3d_builder.gd`, `vegetation_builder.gd`,
  `world_lab_v02_generator.gd`.
- `docs/HARVESTABLE_TREES.md` (étude seule) : 380 pins décoratifs = un
  MultiMesh par variante/sous-maillage ; instancier un `PhysicalTimber` par pin
  coûterait ~380 corps physiques + grilles + labels ; recommande un réservoir
  borné de 12 arbres actifs à 30 m, état par identifiant stable, masquage ou
  reconstruction de lot MultiMesh ; Option B/C évaluées ; **non implémenté**.
- Worktree local `feat/environment-e01` `f635481` : `ENVIRONMENT_ASSETS.md`
  (E0.1 : matériaux PBR CC0, ciel/daylight sur Movement Lab) et
  `ENVIRONMENT_E02.md` (E0.2 : zone industrielle, presets F6/F7/F8) —
  limitations déclarées : géométrie simple, **végétation éparse, pas de LOD ni
  d'occlusion culling**, validation visuelle/FPS non faite. `OST-DOC`.
- Les documents lus ne décrivent pas de pipeline LOD/billboard/imposteur pour
  les arbres du World Lab V0.2 ni de mesures de coût de la forêt actuelle.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | Terrain Terrain3D + collisions, MultiMesh pour les pins décoratifs (3 variantes) et rochers/herbes selon générateur, 6 arbres physiques récoltables, colliders rochers, contrats d'arbre, World Lab V0.2, bibliothèque matériaux/ciel E0.1. `OST-DOC`/`OST-CODE`. |
| Partiellement implémenté | Budget forêt : densité et coût actuels non mesurés ; pas de LOD/billboard décrit pour les arbres ; pas de streaming de cellules (scènes chargées en bloc) ; occultation non validée. |
| Amélioration directement applicable | **Mesurer d'abord** le coût du World Lab V0.2 actuel (instances, draw calls, CPU/GPU ms, mémoire) à caméras fixes et reproductibles ; consigner machine, résolution, renderer et réglages. Toute augmentation de densité doit être un essai chiffré, pas un réglage à l'œil. `BRIDGE-PROPOSAL` |
| Expérimentation nécessaire | Balayage de densité MultiMesh (même caméra, paliers ×1/×2/×4) ; comparaison MultiMesh seul vs promotion d'arbres récoltables (réservoir) ; test d'un imposteur/billboard/LOD pour pins dans le renderer Forward+ ; validation du streaming/LOD Terrain3D sur pentes et chute d'arbres. |
| Incompatible avec l'architecture actuelle | Copier les maillages/textures/valeurs Road to Vostok ; remplacer Terrain3D sans preuve ; ajouter une forêt d'arbres individuels + colliders complets (contraire au profil de coût SOTF/RTV) ; adopter un pipeline UE5 à six paliers GTA sans équivalent Godot mesuré. |
| Intéressant à long terme | Cellules de 50–128 m avec lots MultiMesh + billboards/imposteurs + ombres simplifiées ; résidence des collisions par zone ; LOD/imposteurs ; occlusion culling ; streaming de chunks inspiré Luanti/OpenMW ; génération procédurale FastNoise2 ; contenu par bundles de data assets (Subnautica 2). |
| Insuffisamment documenté | Aucune mesure de performance dans REA ; pas de données de densité/qualité validées pour Ostravon ; pas de budget GPU/collision forêt ; pas d'étude REA sur le terrain/streaming spécifique à Godot hors Terrain3D ciblé ; pas de benchmark World Lab publié dans les docs lus. |

## Systèmes concernés

- `prototypes/fps-sandbox/labs/world_lab_v02/world_lab_v02.gd`,
  `world_lab_v02_generator.gd`, `terrain3d_builder.gd`,
  `vegetation_builder.gd`, `world_lab_v02.tscn`,
  `world_lab_v02_first_playable.tscn`, `pvp_blockout.gd`.
- `prototypes/fps-sandbox/labs/world_lab/*`,
  `systems/lighting/cinematic_vegetation.gd`,
  `systems/lighting/cinematic_climate.gd`,
  `systems/materials/*`, `systems/materials/terrain/*`,
  `assets/environment/forestry/*`, `assets/materials/*`,
  `assets/environments/*`, `addons/terrain_3d/*`, `tools/world_lab_v02/*`.
- Docs : `labs/world_lab_v02/README.md`, `docs/TREE_CONTRACT.md`,
  `docs/HARVESTABLE_TREES.md`, `docs/MATERIAL_FOUNDATION.md`,
  `docs/ORIGINAL_MATERIAL_PIPELINE.md`, `docs/SHADER_LIGHT_WEATHER_LAB.md`,
  `docs/PRIMITIVE_ASSET_CONTRACTS.md`.
- Worktree local de la branche `feat/environment-e01` : `labs/movement_lab/environment*`,
  `labs/environment_showcase/*`, `docs/ENVIRONMENT_ASSETS.md`,
  `docs/ENVIRONMENT_E02.md`, `tools/build_industrial_showcase_e02.gd`.

## À consulter avant intervention

1. `docs/knowledge/workflows/asset-development.md`
2. `docs/knowledge/domains/performance.md`, `harvesting.md`
3. `labs/world_lab_v02/README.md`, `docs/HARVESTABLE_TREES.md`,
   `labs/world_lab_v02/world_lab_v02_generator.gd`,
   `vegetation_builder.gd`, `terrain3d_builder.gd`
4. REA : `games/road-to-vostok/analysis/03`, `05` ;
   `research/reference-games/terrain3d/analysis/01-systems.md` ;
   `research/reference-games/meshoptimizer/analysis/01-systems.md` ;
   `games/gta-v/analysis/03-world-streaming-and-weather.md` ;
   `games/sons-of-the-forest/analysis/16-reusable-mechanisms.md` ;
   `games/death-stranding-2/analysis/09-rendering-lighting-materials.md`.

## Expérimentations recommandées (non obligatoires)

- **EXP-ENV-01** — Baseline reproductible du World Lab V0.2 : 5–6 caméras fixes
  (spawn, lisière, refuge, vue aérienne, zone de rochers), résolution et
  renderer fixés, 3 passes ; relever FPS moyen/P1/P99, CPU, GPU, mémoire,
  nombre d'instances/lots, appels de dessin. Critère : fichier de mesures
  versionné, sans conclusion de gain.
- **EXP-ENV-02** — Balayage de densité contrôlé : ne changer que le nombre
  d'instances MultiMesh (paliers ×1, ×2, ×4) à graine/manifeste fixés ;
  comparer au baseline ; arrêter avant dégradation notable. Documenter le coût
  marginal par millier d'instances.
- **EXP-ENV-03** — Comparer un pin décoratif MultiMesh et un pin récoltable
  physique (collider trimesh, grille, label) sur le même écran ; chiffrer le
  budget par arbre actif avant de choisir le réservoir Option A.
- **EXP-ENV-04** — Prototype isolé d'imposteur/billboard ou de LOD de pin
  (2–3 niveaux) avec le renderer Forward+ ; mesurer et faire valider
  visuellement, sans toucher aux assets de production existants.
- **EXP-ENV-05** — Documenter les réglages Terrain3D utilisés (LOD, collisions,
  régions) et vérifier un parcours à pied + chute d'arbre sur pente ; consigner
  les limites observées.

## Ressources de principes P0 et acquis REA récents (mise à jour 2026-12-22)

Sélection validée par Scott le 22/12/2026 (principes et liens uniquement ;
aucune adoption d'outil, aucune copie de contenu) :

- **[The Level Design Book](https://book.leveldesignbook.com/)** — pré-production,
  layout, blockout, éclairage/lisibilité et études de niveaux (`process/overview`,
  `studies/overview`). Licence CC BY-NC-SA 4.0 pour le texte non attribué,
  attribution et lien requis ; livre explicitement en chantier. À consulter
  pour la composition du monde, les points d'intérêt, la circulation,
  l'exploration et les espaces de combat ; ne pas recopier le texte.
- **[Noclip.website](https://noclip.website/)** — « digital museum of video game
  levels » : observation d'environnements, composition, proportions, placement
  et organisation visuelle. Outil d'observation/recherche uniquement, pas une
  bibliothèque d'assets ; ne rien extraire ni réutiliser ; vérifier les droits
  et ne pas automatiser l'ingestion.
- **[Red Blob Games](https://www.redblobgames.com/)** — explications
  interactives : A*, flow fields, cartes polygonales/Voronoi, bruit, grilles,
  visibilité, interpolation. Utile pour la génération procédurale, la
  navigation, les graphes et l'organisation des territoires ; les exemples de
  code sont MIT/Apache mais aucune intégration Godot n'est validée ici.
- **Acquis REA récents à vérifier** :
  `REA-Game:research/tooling/world-production-pipeline/README.md` et
  `analysis/03-geographic-data.md` (IGN LiDAR HD MNT 50 cm, RGE ALTI 1 m, BD
  TOPO/ORTHO/Forêt, OCS GE, OpenStreetMap, Copernicus GLO-30 ; licences,
  attribution, flux relief → masks → Godot et limites),
  `analysis/04-procedural-generation.md`, `analysis/05-godot-integration.md`,
  `analysis/07-recommendations-and-limits.md` (conserver Terrain3D 1.1.0 comme
  runtime ; sondes exécutées mais aucun benchmark de jeu) et
  `analysis/08-identity-versioning-and-migration.md` (identité permanente,
  version de recette et migration distinctes). Ces documents sont des
  qualifications source-first/probes, pas des décisions d'adoption.

**Limites** : aucune mesure FPS/budget validée pour une forêt Ostravon ; les
données IGN ne sont pas encore acquises ni validées sur le terrain du jeu ; une
ressource de principes ne comble pas à elle seule une lacune projet.
