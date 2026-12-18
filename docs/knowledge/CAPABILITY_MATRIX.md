# Matrice capacités — jeux × domaines × preuves

État : 2026-12-18. Cette matrice est **dérivée** des rapports de couverture
REA-Game ; elle n'ajoute aucune preuve. Le détail fait foi dans
`REA-Game:games/<jeu>/analysis/*coverage*`, `REA-Game:docs/coverage-matrix.md`
(18 jeux × U01-U36, 2026-12-09), `REA-Game:research/domain-coverage-matrix.md`
(88 références × U01-U36, snapshot 2026-12-04) et les dossiers récents.

## 1. Codes

| Code | Sens (REA-Game) |
| --- | --- |
| `S` | Suffisant pour une question nommée : mécanisme soutenu, limites écrites |
| `P` | Partiel : noms/structure seuls, ou un sous-système du domaine |
| `M` | Cartographié : inventaire et frontières, aucune affirmation de mécanisme |
| `U` | Inconnu, bloqué, non tenté ou hors couverture |
| `N` | Non applicable dans le périmètre déclaré |
| `P*` | Dossier récent hors matrice U01-U36 : preuves statiques/historiques ciblées, sans qualification U normalisée |
| `U*` | Dossier récent : domaine non investigué / hors périmètre |

**Rigging** n'est pas un code U : la colonne est une lecture qualitative des
rapports REA (squelette, hiérarchie d'os, IK, retarget, skinning). `P` = noms,
contrôles ou pipeline partiels seulement. Aucun dossier REA ne documente un
retarget complet ni une hiérarchie de squelette complète avec skinning validé.

## 2. Matrice des 22 dossiers binaires

| Jeu | Constr. U23 | Anim. U08 | Locom. U04 | Caméra U05 | Récolte U17 | Craft U21 | Env. U15 | Perf. U33 | Rigging (qualitatif) |
| --- | :--: | :--: | :--: | :--: | :--: | :--: | :--: | :--: | --- |
| Albion Online | P | U | U | U | P | **S** | P | U | U |
| Apex Legends | N | P | **S** | P | N | N | P | U | P (activités/couches/événements prédits, pas de squelette) |
| ARC Raiders | N | U | U | U | P | P | P | U | U |
| Assetto Corsa Rally | N | P | P | P | N | N | P | U | U |
| Bodycam | N | **S** (stack/immersion) | **S** | **S** | N | N | **S** | U | P (ALS, ragdoll, armes : noms) |
| Death Stranding 2 | M | P | P | M | P | P | **S** | U | U |
| Delta Force | N | P | **S** | P | N | N | **S** | U | P (PoseSearch/IK : noms de classes) |
| Delta Force Mobile | N | P | P | P | P | N | P | U | U |
| Farlight 84 | N | P | P | P | P | N | P | U | U |
| GTA V Enhanced | N | P | P | P | N | N | P | U | U |
| inZOI | **S** | P | P | U | P | U | P | U | U |
| Mirror's Edge | N | **S** | **S** | **S** | N | N | P | U | **P** (os/clips/IK/notifies inventoriés ; hiérarchie partielle ; pas de skinning) |
| MotoGP 25 | N | **S** | P | M | N | N | P | U | U |
| Rainbow Six Siege | N | U | **S** | P | N | N | P | U | U (lean = spec comportementale inférée) |
| Road to Vostok Demo | U* | P* | P* | P* | P* | P* | P* | P* (mécanismes, **aucun FPS mesuré**) | P* (personnages 33 os, bras FPS : inventaire) |
| ROB RUN | N | U | P | P | N | N | P | U | P (valeurs de vue d'arme, schémas, pas de rig) |
| Rogue Company | U | P | P | P | U | U | U | U | P (pipeline montage/caméra ; clips bloqués) |
| Sons of the Forest | P | P | U | P | P | P | P | P (optimisations documentées, pas de benchmark) | U (non analysé) |
| Subnautica 2 | **S** | P | **S** | P | **S** | **S** | P | U | U |
| The Finals | N | U | U | U | N | N | P | U | U (gameplay protégé ; seul le modèle de mesure est fourni) |
| Titanfall 2 | N | P | **S** | P | N | N | P | U | P (armes/class-settings ; pas de squelette) |
| Valheim | **S** | U | U | U | U | **S** | P | P (boucle adaptative 5-100/pièce, non mesurée) | U (non investigué) |

Notes de lecture :

- `S` signifie « suffisant pour la question nommée » dans le dossier, **pas**
  « jeu entièrement compris ».
- Aucun `S` en U33 : **aucun jeu n'a été lancé**, aucune mesure de frame time,
  mémoire, latence ou trafic n'existe.
- Road to Vostok, Sons of the Forest, Valheim et Rogue Company sont absents de la
  matrice U01-U36 de 2026-12-09 ; leurs codes viennent de leurs rapports de
  couverture/critères propres ou du périmètre déclaré. Ne pas les comparer
  comme des mesures équivalentes.
- `The Finals` : le dossier 12-15 documente un **modèle et un kit de mesure du
  feel**, pas une architecture de gameplay lisible. `ARC Raiders` et
  `Rainbow Six Siege` sont des frontières de protection.
- `Subnautica 2` : `S` pour construction/contenu vient de données déclarées
  (data assets, enums, noms de classes/champs), pas de comportement exécuté.
- `inZOI` : `S` construction = interpréteur conditions/actions déclaré dans les
  scripts Lua, pas une simulation observée.

## 3. Meilleures sources par domaine prioritaire

| Domaine Ostravon | Meilleure source structurelle (REA-Game) | Sources secondaires / garde-fous | Ce qui n'est que public/prémisse | Ce qui manque |
| --- | --- | --- | --- | --- |
| Construction, placement, snapping | **Sons of the Forest** `games/sons-of-the-forest/analysis/19-placement-and-snapping.md`, `11-construction-architecture.md` ; **Valheim** `games/valheim/analysis/08-construction-placement.md` | Subnautica 2 `analysis/10-base-construction-power-and-flooding.md` (cellules + légalité énumérée) ; `research/systems/economy/resource-custody-and-construction.md` ; `research/reference-games/openclonk` (cycle chantier) ; `research/reference-games/rust` (autorisation/connectivité, documentation) | Sons of the Forest : docs publiques patchs/wiki ; Valheim : aucun runtime | Valeurs de tolérance, ordre des cascades, formules de résistance, prefabs ; **aucune REA de toiture/snapping de toiture spécifique** |
| Support / intégrité structurelle | **Valheim** `games/valheim/analysis/09-structural-integrity.md` (score scalaire local, perte matériau, pairs ≥100°) ; **Sons of the Forest** `analysis/20-support-editing-and-transformation.md`, `11-construction-architecture.md` (graphe typé par famille, `GetStructuralResistanceFactor(maxDepth)`) | Subnautica 2 (énergie/inondation par compartiment, pas de solver de charge) | — | Formule de résistance SOTF, sémantique `maxDepth`, ordre de cascade simultanée, coût réel à grande échelle |
| Sauvegarde / identité / réseau construction | **Sons of the Forest** `analysis/18-timber-lifecycle.md`, `21-plans-persistence-and-scale.md` ; **Valheim** `analysis/05-persistence-and-networking.md` et §8-9 du dossier | `research/systems/netcode/synchronization-and-transaction-boundaries.md`, `research/reference-games/trinitycore` (identité persistante) | The Finals : serveur autoritaire comme prémisse publique | Aucun protocole capturé ; remboursements/transactions non observés ; autorité propriétaire-local Valheim non transposable telle quelle |
| Rigging / squelette | **Mirror's Edge** `games/mirrors-edge/analysis/13-character-rig-and-animation-inventory.md`, `16-hierarchy-and-notify-timing.md`, `05-animation-and-first-person-body.md` | Rogue Company `analysis/06-animation-pipeline.md` (pipeline montage/skin) ; Delta Force `analysis/20-animation-system.md` (facade IK/animations) ; Apex `analysis/09-animation-and-predicted-events.md` | — | Pas de hiérarchie complète + skinning validé, pas de retarget/root motion détaillé, pas de IK deux mains/outils chiffrée, pas de ragdoll détaillé ; les REA ne documentent pas les squelettes des autres jeux |
| Animation / couches / événements | **Mirror's Edge** `analysis/05-animation-and-first-person-body.md`, `13`, `15-animation-clip-data.md`, `16-hierarchy-and-notify-timing.md` (moves → états anim, 54 nodes, notifies ; swings spring/recoil) | Apex `analysis/09-animation-and-predicted-events.md` (1 030 activités, événements prédits) ; Delta Force `analysis/20-animation-system.md` (PoseSearch, snapshot poses, IK mains G/D) ; `research/reference-games/o3de` (priorités/transitions), `motion-matching` (features), `ozz-animation` (échantillonnage) | SOTF : animations d'interaction documentées publiquement seulement | Pas de valeurs de blend/masques, pas de synchronisation de pas mesurée, pas de motion matching Godot évalué, pas d'intégration outil+locomotion documentée dans une REA |
| Locomotion / traversée | **Titanfall 2** `analysis/16-movement-algebra.md`, `17-master-movement-order.md`, `14-observed-logic.md`, `20-input-grace-and-jump.md`, `08-wallrun-spec.md`, `09-grapple-spec.md` | **Mirror's Edge** `analysis/03-gameplay-systems.md`, `04-movement-physics-and-collision.md`, `08-tuning-reference.md` ; **Apex** `analysis/08`, `12` ; **Rainbow Six Siege** `analysis/08`, `09` (lean, spec inférée) ; Rogue Company `analysis/07-roll-movement-mode.md` (5 timers) ; `research/reference-games/xonotic`, `simple-fps-controller` | The Finals : prémisse serveur + mobilité par classe (public) | Friction au sol TF2 ouverte ; formule exacte de marche Apex non pleinement reconstruite ; aucune mesure de courbes/degrés de liberté en jeu ; valeurs R6 non récupérables |
| Caméra | **Mirror's Edge** `analysis/05` §5 (swan-neck, FOV 1P 100, limites) ; **The Finals** `analysis/13-feel-model.md` (modèle de mesure) | Bodycam `analysis/04-realism-and-immersion.md` (stack 5 couches, shake bus), `06-render-and-immersion-internals.md` ; `research/systems/gameplay/combat-transitions-and-camera-coherence.md` ; Godot `analysis/03-camera-spring-arm.md` | The Finals : options/prémisses publiques, aucune valeur | Pas de head bob/sway chiffré par référence, pas de composition de pile caméra mesurée, pas de validation ergonomique/motion sickness |
| Gun feel / armes | **Apex** `analysis/15-recoil-spread-ads-and-aim-assist.md` (taxonomie spread, pattern + spring + shot index, ADS, aim assist) ; **Titanfall 2** `analysis/18-weapons-and-damage.md` (schéma d'arme) | ROB RUN `inventory/weapon-view-values.json` (valeurs scalaires de vue d'arme, 46 armes) ; The Finals `analysis/13`, `14` (kit recul/cinématique) ; Bodycam `analysis/04`, `06` (FOV arme séparé, optique) | — | Aucune formule exacte de recul/spread/spring ; aucune mesure de latence perçue ni de hit feedback ; valeurs ROB RUN = données d'un jeu, pas cibles |
| Récolte / arbres / transformation | **Sons of the Forest** `analysis/12-tree-harvest-architecture.md`, `10-native-harvesting.md`, `18-timber-lifecycle.md`, `03-gameplay-systems.md` | Valheim `analysis/03-gameplay-systems.md` (ressources/consommation/démontage), `games/road-to-vostok/analysis/04-gameplay-interaction-audio.md` (objets/possession), `research/reference-games/0ad`, `openclonk`, `minetest-game` | SOTF docs publiques (hache/tronçonneuse, rendement) | Valeurs de seuils/forces de chute/masse/revenus ; mappage hit→cellule runtime ; ordre de chute ; pas de REA dédiée au minage/aux gisements |
| Environnement / forêt / terrain | **Road to Vostok** `analysis/03-assets-terrain-rendering.md`, `05-performance-and-authoring.md` (MultiMesh 600–813 lots, 46k–60k instances, billboards 4 triangles, ombres 8 triangles, cellules 50 m) ; **Terrain3D** `research/reference-games/terrain3d/analysis/01-systems.md` (clipmap/collision) | GTA V `analysis/03-world-streaming-and-weather.md` (6 niveaux LOD, streaming par noms) ; DS2 `analysis/09-rendering-lighting-materials.md` (LOD/imposteurs noms) ; `fastnoise2`, `meshoptimizer`, `luanti`, `openmw`, `godot-voxel-tools` | No Man's Sky, Satisfactory (documentation) | **Aucun FPS ni budget mesuré** ; densité/qualité optimales inconnues ; pas de validation MultiMesh+Godot4 dans REA ; données purement nommées pour GTA/DS2 |
| Performance | Aucun mécanisme mesuré ; seulement des **mécanismes candidats** : Road to Vostok `05`, Valheim `03`/`09` (updater adaptatif), Bodycam `06` (budgets/qualité), Godot/Terrain3D/Jolt/meshoptimizer/Tracy/Perfetto | `research/systems/performance/runtime-scheduling-and-determinism.md` ; `research/systems/rendering/frame-handoff-and-observation.md` | — | **U33 = U pour tous** : aucun frame time, mémoire, latence, bande passante, budget CPU/GPU mesuré |
| Inventaire / craft / économie | **Subnautica 2** `README.md`, `analysis/03-survival-crafting-progression.md`, `05-content-model-and-taxonomy.md` (bundle de data assets) ; **Road to Vostok** `analysis/04` (ItemData/SlotData/Pickup/UI mélangés) | BitCraft/Albion (marchés, coffre, guildes), TrinityCore/OpenSimulator (identité persistante), `research/systems/economy/resource-custody-and-construction.md` | Eco/Foxhole/Rust (documentation) | Pas de runtime ni de valeurs d'équilibrage ; la séparation UI/modèle de Road to Vostok est un contre-exemple à éviter |
| Réseau / autorité / prédiction | **Valheim** `analysis/05-persistence-and-networking.md` + `09` (ZDO, propriétaire-local 2 s, deltas) ; **Sons of the Forest** `analysis/14-runtime-persistence-and-networking.md` (Bolt, anticipation/rejet) | `research/systems/netcode/prediction-and-snapshots.md`, `remote-reference-comparison.md`, `synchronization-and-transaction-boundaries.md` ; Quake III/Unvanquished/Veloren/Netfox ; Apex `analysis/05` (netchan/validation) | The Finals : serveur autoritaire (prémisse) | Aucune capture, latence, perte, bande passante ou comportement runtime ; prédiction animation/physique réseau non observée |

## 4. Résultats négatifs — ce qui n'apporte rien d'exploitable

| Recherche / source | Domaine visé | Constat |
| --- | --- | --- |
| ARC Raiders (gameplay), The Finals (code gameplay), Rainbow Six Siege (implémentation) | Construction, animation, locomotion, gun feel | Frontières de protection : aucun plaintext gameplay ; seules les prémisses publiques ou spécifications inférées existent |
| Valheim U04/U05/U08 | Locomotion, caméra, animation | Non investigués (hors périmètre de la reconnaissance construction) |
| Sons of the Forest : animation/rig détaillés | Animation, rigging | Seules des animations d'interaction publiques sont documentées ; aucune donnée de squelette, de masque ou de blend |
| Squelettes des jeux hors Mirror's Edge, Rogue, Delta, Apex, Bodycam, Road to Vostok | Rigging/retarget | Aucune REA ne documente ces squelettes ; ne pas inférer depuis des vidéos ou des noms de classes |
| Sujet « toiture modulaire / snapping de toiture » dans REA-Game | Construction | Aucune étude dédiée : les mécanismes de snapping génériques (Valheim/SOTF) sont le seul socle ; Ostravon P0.1.6/P0.1.6.1 est une proposition locale non adoptée |
| Performance U33 (tous jeux) | Performance | `U` partout ; aucun jeu lancé ; aucune mesure |
| The Finals : constantes mouvement/tir/caméra | Locomotion, caméra, gun feel | Explicitement non récupérables (code protégé) ; seul le modèle de mesure est livré |
| Rogue Company : clips/valeurs du roll | Animation, locomotion | Bloqués par l'archive protégée ; seuls le modèle de données et des noms de mécanismes sont établis |
| GTA V / Death Stranding 2 : valeurs, géométrie | Environnement, rendu | Noms seulement ; GTA V est provisoire (repack) ; DS2 a un bloqueur d'autorité |
| Corpus distant : runtime, équilibrage, chemins non inspectés | Tous | Études source-first/docs ciblées, pas des benchmarks ; ne pas généraliser hors des plages inspectées |
| Recherches locales non consolidées | Tous | Le bilan de migration 2026-12-17 ne trouve aucune recherche originale manquante hors REA-Game ; les dossiers locaux de recherche historique (hors dépôt) sont des sources déjà consolidées |

## 5. Limites de cette matrice

- Les codes `S/P/M/U/N` sont ceux des rapports REA ; ils ne mesurent ni la
  qualité d'implémentation, ni la facilité de transfert vers Godot.
- La matrice 18 jeux date du 2026-12-09 ; quatre dossiers plus récents sont
  intégrés avec des notes séparées. La matrice 92 références n'est pas
  régénérée depuis le snapshot de 88 références du 2026-12-04.
- La pertinence pour Ostravon est **contextuelle** : un `S` sur un jeu Unity/UE
  ne signifie pas une compatibilité Godot supérieure ; l'architecture abstraite
  se transpose, les valeurs et le code non.
