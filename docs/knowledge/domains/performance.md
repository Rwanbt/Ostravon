# Performances — fiche connaissance

## Connaissances essentielles

- **Constat central : zéro mesure runtime dans REA-Game.** La matrice U33
  (Performance and memory) vaut `U` pour les 18 jeux de la matrice de couverture
  (2026-12-09) : aucun jeu n'a été lancé, aucun frame time, temps CPU/GPU,
  mémoire, latence réseau ou bande passante n'a été mesuré. Les dossiers plus
  récents (Sons of the Forest, Valheim, Road to Vostok, Rogue Company) ne
  fournissent pas non plus de benchmark. Toute affirmation de gain est donc une
  **hypothèse à mesurer**. `REA-UNKNOWN`.
- **Mécanismes candidats décrits sans mesure** :
  - Road to Vostok (étude historique) : fusion statique par matériau, collisions
    fusionnées par surface, ombres factices 8 triangles, billboards 4 triangles
    à fondu 60–80 m, MultiMesh par lots (600–813 lots, 46k–60k instances,
    cellules 50 m), LOD de maillage, plages de visibilité (80 m arbres, 150 m
    rochers, 600 m arbres endommagés), cache de pipelines D3D12 (208 fichiers,
    46,4 Mo), préchauffage shaders (~3 s), textures BC (2,3 Go), LOD d'animation
    PNJ 60/15/1 Hz, LOD de perception IA 0,05–0,5 s, herbe basculée à 40 m,
    pool de 10 IA pour 3 actives, chargement par scène sans streaming, physique
    120 Hz. Aucun FPS mesuré, effets « attendus » seulement.
  - Valheim : `WearNTearUpdater` round-robin adaptatif 5–100 pièces/image visant
    ~1 s ; `ZNetScene` crée/détruit les instances autour des zones actives à
    30 Hz ; sauvegarde par chunks sales ; court-circuit du support hors zone
    active. Aucune mesure de coût à grande échelle.
  - Bodycam : graphe compute d'immersion (distorsion, grain, film damage,
    artefacts de compression), paliers de qualité, résolution dynamique,
    chaîne optique avec réductions de résolution internes ; valeurs et coûts
    inconnus.
  - SOTF : LOD/billboards/HLOD, fusion de colliders, grilles de coupe à portée
    dédiée ; documentation publique de patchs sur les optimisations, pas de
    benchmark.
  - World Lab/Godot : Terrain3D sépare LOD et résidence des collisions ;
    Jolt expose restauration d'état/déterminisme ; meshoptimizer fournit
    réordonnancement et simplification ; Godot Engine expose des chemins
    renderer clustered/mobile et de l'observabilité ; Tracy/RenderDoc/Perfetto
    fournissent des contrats de trace/capture (source-first, non exécutés).
- **Cadre de mesure transverse** : `research/systems/performance/runtime-scheduling-and-determinism.md`
  et `rendering/frame-handoff-and-observation.md` insistent sur la définition
  d'une charge de travail, d'une configuration, de révisions, de pertes
  d'observation et de critères d'acceptation **avant** d'exécuter une mesure.
  `REA-INFERRED`.
- **Aucune formule ni budget chiffré utilisable** : pas de budget CPU/GPU,
  pas de cible de tick, pas de coût unitaire MultiMesh/physics/UI dans REA.

## Sources exactes

- `REA-Game:docs/coverage-matrix.md` (ligne U33 = `U` partout) ;
  `REA-Game:research/domain-coverage-matrix.md` (U33 : 0 S, 0 P déclaré) ;
  `REA-Game:docs/profiling-plan.md` (ce que mesurerait U33, aucune mesure) ;
  `REA-Game:docs/what-is-missing.md` (§ « Cross-cutting gaps »).
- `REA-Game:games/road-to-vostok/analysis/05-performance-and-authoring.md`
  (§14 mécanismes/limites) ; `03-assets-terrain-rendering.md`.
- `REA-Game:games/valheim/analysis/09-structural-integrity.md` §4 ;
  `03-gameplay-systems.md` (§ Performance-relevant facts) ;
  `13-coverage-and-closure.md` (U33).
- `REA-Game:games/bodycam/analysis/06-render-and-immersion-internals.md` ;
  `REA-Game:games/sons-of-the-forest/analysis/16-reusable-mechanisms.md`
  (M13, coûts qualitatifs) et `12-tree-harvest-architecture.md` (surfaces perf).
- Références distantes : `terrain3d/analysis/01-systems.md`,
  `jolt-physics/analysis/01-systems.md`, `meshoptimizer/analysis/01-systems.md`,
  `godot-engine/analysis/01-systems.md`, `tracy/`, `renderdoc/`, `perfetto/`,
  `bgfx/`, `filament/`.
- Synthèses : `research/systems/performance/runtime-scheduling-and-determinism.md`,
  `research/systems/rendering/frame-handoff-and-observation.md`.

## Limites

- Tous les « mécanismes » listés sont des lectures de code/configuration ou des
  notes de patch : **aucune causalité de gain n'est prouvée**, encore moins
  transposée à Godot.
- Road to Vostok : pas de FPS, étude historique agrégée, valeurs et choix d'un
  autre projet.
- Les références distantes sont des plages ciblées ; Tracy/RenderDoc/Perfetto
  ne sont pas intégrés à Ostravon et aucune capture réelle n'existe dans REA.
- Ne pas citer un « budget » REA : il n'y en a pas. Les budgets doivent être
  fixés par Ostravon sur sa machine cible et son mode de jeu.

## Implications pour Ostravon

Instruments et pratiques présents dans le dépôt (`OST-DOC` / `OST-CODE`) :
diagnostics F4 du Gunplay/Movement Lab (projectiles actifs, pic, temps de vol,
requêtes/tick, P95/P99 CPU du simulateur), `TICK_STATS` P50/P95/P99 journalisés
toutes les 10 s par le serveur dédié (`network/server_tick_monitor.gd`), suites
headless `tests/run_all.*` (341 scénarios déclarés dans `tests/scenarios.txt`),
labo lumière/météo avec métriques mémoire/budget/qualité adaptative
(`labs/shader_light_weather_lab/{adaptive_quality,memory_metrics,render_budget,profile_store}.gd`),
mesures d'assets PBR existantes (`docs/material-evidence/*.json` sur RTX 3060),
presets de qualité E0.2 F6/F7/F8. Ces instruments sont **ponctuels** ; les
documents lus ne présentent pas de baseline consolidée par scénario de jeu
(mouvement, forêt, construction, animation) ni de budget CPU/GPU validé.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | Tests headless, diagnostics F4 locaux, `TICK_STATS` serveur, labo de métriques rendu/lumière, presets qualité, mesures d'assets ponctuelles. `OST-DOC`. |
| Partiellement implémenté | Baseline reproductible inter-scènes, budgets par sous-système, profilage GPU/CPU réel des scènes de jeu, comparaison avant/après versionnée. |
| Amélioration directement applicable | Définir un **protocole de scénario** (caméras/positions fixes, résolution, renderer, graine, durée, machine, commit) et stocker les résultats JSON à côté des scènes concernées ; commencer par mesurer sans optimiser. `BRIDGE-PROPOSAL` |
| Expérimentation nécessaire | Baseline World Lab V0.2 (densité), construction P0.1.6.1 (143/212 pièces/collisions convexes), lab d'animation (masque + clip mining), mouvement/glissade, serveur dédié (tick p95/p99). |
| Incompatible avec l'architecture actuelle | Adopter un budget ou un mécanisme parce qu'il est « documenté » dans un autre jeu ; activer le streaming/LOD global avant d'avoir mesuré ; optimiser au hasard sans trace. |
| Intéressant à long terme | Observabilité structurée (zones/événements, traces type Tracy/RenderDoc/Perfetto), LOD/imposteurs/occlusion, updater adaptatif, cache de shaders, compression de maillages, tests de non-régression de performance en CI sur runner dédié. |
| Insuffisamment documenté | **Tout chiffre de performance** : aucun jeu profilé, aucune mesure des scènes Ostravon dans les docs lus, aucun budget validé, aucun coût du réservoir d'arbres ou des pièces construction. |

## Systèmes concernés

- `prototypes/fps-sandbox/network/server_tick_monitor.gd`,
  `network/multiplayer_lab.gd`, `network/server_probe.gd`.
- `prototypes/fps-sandbox/labs/shader_light_weather_lab/*` ;
  `labs/world_lab_v02/*` ; `labs/gunplay_lab/lab_world_physics.gd` ;
  `labs/construction_lab/*` (branche `exp/construction-p016`).
- `prototypes/fps-sandbox/tests/scenarios.txt`, `tests/run_all.sh`,
  `tests/run_all.ps1`, `tests/run_arena_network_probe.*` ;
  `tools/world_lab_v02/*`, `tools/measure_primitive_assets.gd` ;
  `docs/runbooks/budget.md` (budgets d'exploitation, distincts du frame budget).

## À consulter avant intervention

1. `docs/knowledge/workflows/movement-development.md` ou
   `workflows/asset-development.md` selon le domaine
2. `docs/knowledge/domains/environment.md`, `harvesting.md`, `construction.md`
3. `REA-Game:docs/profiling-plan.md`, `REA-Game:docs/what-is-missing.md`,
   `REA-Game:research/systems/performance/runtime-scheduling-and-determinism.md`
4. Instruments Ostravon listés ci-dessus + machine cible et réglages
   renderer/résolution utilisés.

## Expérimentations recommandées (non obligatoires)

- **EXP-PERF-01** — Baseline multi-scènes : Movement Lab, World Lab V0.2,
  Construction P0.1.6.1 (scène de revue), Human Rig Lab (acteur E) ; 3 passes
  par scène, machine/résolution/commit consignés ; FPS moyen/P1/P99, CPU, GPU,
  mémoire, draw calls, instances ; publier un JSON par scène sans optimisation.
- **EXP-PERF-02** — Comparaison ciblée : une seule variable à la fois
  (densité MultiMesh, nombre d'arbres promus, nombre de pièces/colliders
  convexes, résolution des ombres, qualité AA) ; produire un tableau coût
  marginal / bénéfice visuel et faire valider le compromis.
- **EXP-PERF-03** — Boucle serveur : relever `TICK_STATS` du serveur local
  headless à 2 joueurs puis charge de test ; documenter p95/p99 et coût de la
  réplication (le réseau d'Ostravon et les travaux d'Erwan ne sont pas modifiés).
- **EXP-PERF-04** — Observabilité : vérifier qu'un test/commande unique peut
  rejouer les scénarios et comparer deux JSON ; refuser toute régression > seuil
  fixé par Scott sur les scènes de référence.
