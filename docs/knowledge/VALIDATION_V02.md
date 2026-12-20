# Validation Knowledge Bridge V0.2 — cinq exercices documentaires

État : 2026-12-20. **Simulation documentaire uniquement** : aucun gameplay,
asset, animation, scène, contrat ou branche existante n'a été modifié ; aucun
test Godot n'a été relancé pour cette validation. Les volumes sont mesurés en
octets sur les fichiers réels (estimation tokens = octets ÷ 4, heuristique) et
comptés en fichiers entiers même si seule une section est lue : c'est une borne
haute. Référence REA-Game : `origin/main` `4aa0f48` (1 505 fichiers suivis,
1 412 fichiers texte/données = 33 884 005 octets, ~8,47 M tokens estimés).

## 1. Synthèse des volumes

| Exercice | Docs bridge | Docs REA | Docs locaux Ostravon | Total docs | Octets | Tokens est. | Part du corpus REA | Réduction vs REA exhaustive |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1. Arbre récoltable | 12 | 4 | 3 | 19 | 207 152 | ~51,8 k | 0,611 % | ~164× |
| 2. Matériau forestier | 8 | 4 | 2 | 14 | 342 360 | ~85,6 k | 1,010 % | ~99× |
| 3. Optimisation d'une parcelle forestière | 7 | 6 | 2 | 15 | 160 075 | ~40,0 k | 0,472 % | ~212× |
| 4. Correction d'une animation de minage | 8 | 3 | 2 | 13 | 194 319 | ~48,6 k | 0,573 % | ~174× |
| 5. Création d'une machine industrielle | 10 | 6 | 1 | 17 | 206 256 | ~51,6 k | 0,609 % | ~164× |

Lecture : le bridge évite de charger les ~8,47 M de tokens du corpus REA, mais
les fichiers complets restent volumineux (0,47–1,01 % du corpus, soit
40–86 k tokens estimés en borne haute). En pratique, l'agent ne lit que les
sections utiles des registres et des rapports ciblés ; le noyau minimal est
`INDEX.md` + `ROUTING_MATRIX.md` + fiches domaine + workflow. Aucun exercice ne
charge `INVENTORY.md`, `CAPABILITY_MATRIX.md`, `APPLICATION_MAP.md` ou
`GAPS.md` par défaut.

## 2. Exercice 1 — Créer un arbre récoltable

- **Routage** : `ROUTING_MATRIX.md` lignes Forestry Factory + Physique/Animation.
- **Documents retrouvés** : 12 docs bridge (`INDEX.md`, `ROUTING_MATRIX.md`,
  `domains/harvesting.md`, `environment.md`, `performance.md`, `animation.md`,
  `character-rigging.md`, `workflows/asset-development.md`,
  `animation-development.md`, `TECHNOLOGY_REGISTRY.md`, `TOOL_SELECTION.md`,
  `PROVENANCE_REGISTRY.md`) ; 4 sources REA
  (`REA-Game:games/sons-of-the-forest/analysis/12-tree-harvest-architecture.md`,
  `10-native-harvesting.md`, `18-timber-lifecycle.md`,
  `REA-Game:research/tooling/technology-ecosystem-2026/analysis/05-native-godot-4-7-2-audit.md`) ;
  3 fichiers Ostravon (`prototypes/fps-sandbox/docs/TREE_CONTRACT.md`,
  `HARVESTABLE_TREES.md`, `systems/harvesting/physical_timber.gd`).
- **Procédures sélectionnées** : `workflows/asset-development.md` (cadre,
  contrat, provenance, validation Godot) + `workflows/animation-development.md`
  (abattage, masque, outil) + `TOOL_SELECTION.md` §4.1 et §4.5.
- **Outils recommandés** : Blender 5.3 headless + script versionné ;
  `PhysicalTimber` existant ; Jolt natif ; `ImporterMesh.generate_lods` /
  meshoptimizer ; FastNoiseLite pour les masques de distribution ; validation
  Godot headless.
- **Contraintes identifiées** : ne pas remplacer le contrat d'arbre ni le
  système de récolte ; données de récolte (identifiant stable, groupes
  cassables, collisions, sockets) à préserver à travers les LOD ; distinguer
  arbre visuel MultiMesh et arbre physique ; ne pas copier les valeurs SOTF.
- **Risques** : simplification qui casse les données de récolte ou la silhouette ;
  collisions fines qui tunnelisent ; confusion entre mesure visuelle et
  recette humaine ; poids/licences des arbres externes (Tevy CC0, textures CC0).
- **Critères de validation** : contrat TREE respecté, dimensions/pivot/ancres,
  zéro triangle dégénéré, import Godot, LOD testé sur les données de récolte,
  recette humaine (aspect, abattage, branches, grumes) et test de persistance
  selon le jalon.
- **Documents manquants** : pas de fiche dédiée « Forestry Factory » ; pas de
  rapport de mesure de coût d'un arbre récoltable dans cette configuration ;
  les travaux de laboratoire forestier locaux ne sont pas fusionnés dans
  `origin/dev` et ne sont donc pas cités comme documents suivis.

## 3. Exercice 2 — Créer un matériau forestier

- **Routage** : `ROUTING_MATRIX.md` ligne Matériaux (et Forestry).
- **Documents retrouvés** : 8 docs bridge (`INDEX.md`, `ROUTING_MATRIX.md`,
  `domains/environment.md`, `domains/performance.md`,
  `workflows/asset-development.md`, `TECHNOLOGY_REGISTRY.md`,
  `TOOL_SELECTION.md`, `PROVENANCE_REGISTRY.md`) ; 4 sources REA
  (`REA-Game:research/reference-games/ghost-recon-breakpoint/analysis/grb-002/03-comparative-visual-analysis.md`,
  `07-production-methods-and-tools.md`,
  `grb-001/05-materials-and-texture-placement.md`,
  `REA-Game:research/tooling/technology-ecosystem-2026/analysis/02-materials-vfx-and-engines.md`) ;
  2 docs Ostravon (`prototypes/fps-sandbox/docs/MATERIAL_FOUNDATION.md`,
  `ORIGINAL_MATERIAL_PIPELINE.md`).
- **Procédures sélectionnées** : `workflows/asset-development.md` +
  `TOOL_SELECTION.md` §4.1/4.3 (porte licence, PBR, export, validation).
- **Outils recommandés** : pipeline PBR et travaux matériaux existants d'abord ;
  cartes CC0 (Poly Haven/ambientCG) + Blender ; Material Maker **seulement** en
  pilote `EXP-TECH-MAT-01` après validation ; FastNoiseLite pour masques de
  variation ; validation Godot.
- **Contraintes identifiées** : convention normale OpenGL Y+, canaux PBR,
  répétition et densité de texel, mémoire/VRAM, cohérence colorimétrique avec
  la scène réelle, conservation des sources `.ptex` et provenance des images.
- **Risques** : outil supplémentaire et licence des images externes ; export
  headless Material Maker à revérifier ; ne pas confondre captures GRB-002
  (statistiques d'image en espace d'affichage) avec valeurs physiques PBR ;
  risque de surcharge du pipeline existant.
- **Critères de validation** : matériau reproductible depuis source + commande,
  comparaison avant/après dans la même scène/lumière, revue visuelle humaine,
  VRAM/répétition mesurées, provenance complète.
- **Documents manquants** : pas de fiche « matériaux » autonome (route via
  environment/performance) ; pas de pilote Material Maker local ; les travaux
  matériaux locaux d'Erwan ne sont pas tous fusionnés dans `origin/dev` et
  restent à vérifier dans leur worktree.

## 4. Exercice 3 — Optimiser une parcelle forestière

- **Routage** : `ROUTING_MATRIX.md` lignes Forestry Factory + Optimisation.
- **Documents retrouvés** : 7 docs bridge (`INDEX.md`, `ROUTING_MATRIX.md`,
  `domains/environment.md`, `domains/performance.md`,
  `workflows/asset-development.md`, `TECHNOLOGY_REGISTRY.md`,
  `TOOL_SELECTION.md`) ; 6 sources REA
  (`REA-Game:games/road-to-vostok/analysis/03-assets-terrain-rendering.md`,
  `05-performance-and-authoring.md`,
  `REA-Game:research/reference-games/meshoptimizer/analysis/01-systems.md`,
  `terrain3d/analysis/01-systems.md`,
  `REA-Game:research/reference-games/ghost-recon-breakpoint/analysis/grb-002/07-production-methods-and-tools.md`,
  `REA-Game:research/tooling/technology-ecosystem-2026/analysis/05-native-godot-4-7-2-audit.md`) ;
  2 docs Ostravon (`prototypes/fps-sandbox/docs/HARVESTABLE_TREES.md`,
  `labs/world_lab_v02/README.md`).
- **Procédures sélectionnées** : `domains/performance.md` (mesurer d'abord,
  protocole scénario) + `workflows/asset-development.md` +
  `TOOL_SELECTION.md` §4.5.
- **Outils recommandés** : instruments existants de profilage/budget, Terrain3D,
  `ImporterMesh.generate_lods`/meshoptimizer, FastNoiseLite pour les masques ;
  `gltfpack` seulement après test isolé d'import Godot.
- **Contraintes identifiées** : mêmes caméras, même commit, même résolution ;
  `SurfaceTool.generate_lod` est déprécié ; les LOD d'import préservent mieux
  attributs mais ne gèrent ni transparence, ni imposteurs, ni draw calls ;
  aucune mesure FPS générique dans REA (U33 = U).
- **Risques** : optimiser à l'aveugle ; interpréter la simplification
  géométrique comme solution aux primitives/transitions LOD/arbres disparus/
  ombres ; casser les données de récolte ; régressions visuelles.
- **Critères de validation** : baseline JSON avant/après, frame time/CPU/GPU/
  mémoire/draw calls/instances, capture visuelle, intégrité des données de
  récolte, décision humaine sur le compromis.
- **Documents manquants** : pas de baseline consolidée de la parcelle forestière
  dans les docs suivis ; pas de résultats de mesure locaux fusionnés ; pas de
  fiche dédiée « Forestry Factory ».

## 5. Exercice 4 — Corriger une animation de minage

- **Routage** : `ROUTING_MATRIX.md` ligne Animation Factory.
- **Documents retrouvés** : 8 docs bridge (`INDEX.md`, `ROUTING_MATRIX.md`,
  `domains/animation.md`, `domains/character-rigging.md`,
  `domains/locomotion.md`, `workflows/animation-development.md`,
  `TECHNOLOGY_REGISTRY.md`, `PROVENANCE_REGISTRY.md`) ; 3 sources REA
  (`REA-Game:games/mirrors-edge/analysis/05-animation-and-first-person-body.md`,
  `REA-Game:games/apex-legends/analysis/09-animation-and-predicted-events.md`,
  `REA-Game:research/tooling/technology-ecosystem-2026/analysis/04-physics-navigation-animation-optimization.md`) ;
  2 docs Ostravon (`prototypes/fps-sandbox/labs/animation_lab/README.md`,
  `player/character_visual.gd`).
- **Procédures sélectionnées** : `workflows/animation-development.md` (cadre,
  intégration sans figer les jambes, tests, recette) + `TOOL_SELECTION.md` §4.4.
- **Outils recommandés** : Godot `AnimationTree`/masques par os, squelette
  canonique, RGB MoCap déjà installé pour diagnostic/retake éventuel, scripts de
  retarget existants ; ozz seulement après mesure d'un goulot CPU ; ActionForge
  en référence manuelle.
- **Contraintes identifiées** : clip de minage local non bouclé, outil non tenu,
  pas d'intégration gameplay/réseau ; travaux `feat/animation-mining-v01` et
  `exp/human-rig-factory-v02` non fusionnés dans `origin/dev` ; ne pas
  remplacer le rig existant ; poids tiers RGB MoCap à tracer.
- **Risques** : jambes figées, mains décrochées, double impact, foot sliding,
  régression des transitions/équipements, licence des poids/clips ; ne pas
  lancer de nouvelle série avant diagnostic.
- **Critères de validation** : cause identifiée par trace, continuité
  première/dernière image, contact au sol mesuré, suivi des jambes, un impact
  par cycle, test de non-régression, recette visuelle humaine.
- **Documents manquants** : `labs/mining_motion_lab`, `labs/human_rig_lab` et
  assets/scripts de `feat/animation-mining-v01` absents d'`origin/dev` (travaux
  locaux non publiés) ; aucun rapport de diagnostic des jambes figées dans les
  documents suivis ; pas de fiche dédiée « Animation Factory ».

## 6. Exercice 5 — Créer une machine industrielle

- **Routage** : `ROUTING_MATRIX.md` ligne Production industrielle.
- **Documents retrouvés** : 10 docs bridge (`INDEX.md`, `ROUTING_MATRIX.md`,
  `domains/construction.md`, `domains/inventory.md`, `domains/performance.md`,
  `workflows/construction-development.md`, `asset-development.md`,
  `TECHNOLOGY_REGISTRY.md`, `TOOL_SELECTION.md`, `PROVENANCE_REGISTRY.md`) ;
  6 sources REA (`REA-Game:games/satisfactory/analysis/06-machines-and-production-cycles.md`,
  `11-industrial-construction.md`, `14-performance-and-distant-simulation.md`,
  `REA-Game:research/reference-games/satisfactory/analysis/03-industrial-systems.md`,
  `REA-Game:research/reference-games/ghost-recon-breakpoint/analysis/grb-001/10-architecture-and-infrastructure.md`,
  `grb-002/07-production-methods-and-tools.md`) ; 1 doc Ostravon
  (`prototypes/fps-sandbox/docs/PRIMITIVE_ASSET_CONTRACTS.md`).
- **Procédures sélectionnées** : `workflows/construction-development.md` +
  `workflows/asset-development.md` + `TOOL_SELECTION.md` §4.1.
- **Outils recommandés** : Blender headless + manifeste, contrats de
  construction existants (worktree `exp/construction-*` à vérifier), Jolt natif,
  meshoptimizer, catalogue d'objets/recettes et inventaire existants.
- **Contraintes identifiées** : aucune fiche ni contrat « machine industrielle »
  dans V0.1/V0.2 ; commencer par une machine manuelle simple avant
  l'automatisation ; les valeurs Satisfactory sont des données déclarées, pas
  des cibles ; les profils de construction ne sont pas suivis dans `origin/dev`
  (travaux en worktrees `exp/construction-*`) ; persistance et réseau non
  implémentés pour l'industrie.
- **Risques** : sur-ingénierie prématurée, collisions/contraintes Jolt non
  mesurées, coût serveur de la simulation industrielle, cohérence des identités
  d'objets/transactions, dépendances de licence des assets.
- **Critères de validation** : contrat de dimensions/collisions/interaction,
  validation d'import Godot, test d'interaction et d'état (entrée/sortie/stock),
  mesure de coût, test de non-duplication, revue humaine de lisibilité.
- **Documents manquants** : pas de fiche « Production industrielle » ni de
  contrat machine ; profils/lab de construction absents d'`origin/dev` ;
  aucune mesure Jolt/Satisfactory propre au projet ; REA Satisfactory limité
  aux données déclarées.

## 7. Conclusion de validation

- Le Knowledge Bridge V0.2 retrouve, pour les cinq missions, les sources, fiches,
  workflows, outils, contraintes, risques et critères de validation attendus,
  sans charger tout le corpus (0,47–1,01 % du corpus REA en borne haute).
- Les limites sont explicites : fiches factory dédiées non créées, travaux
  locaux non fusionnés, licences ouvertes, absence de mesures runtime.
- Aucun test Godot n'a été exécuté pour cette validation ; aucune conclusion de
  performance ou de qualité d'asset n'est tirée de ces exercices.
