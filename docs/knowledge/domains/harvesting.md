# Récolte et interactions — fiche connaissance

## Connaissances essentielles

- **Sons of the Forest — entaille locale + seuil agrégé.** La coupe d'arbre
  repose sur une grille `TreeCutGrid` (layers/rings/segments, cellules
  `TreeCutCell` avec 8 drapeaux directionnels et liens avant/arrière, compteurs
  `removedCount`/`removedPercent`) ; des blocs collisionnels mappent un trigger
  vers un `cellId` (le mappage exact hit→cellule au runtime reste inconnu).
  L'abattage combine **deux portes** : retrait local de cellules + test de
  ratio agrégé (`CheckPercentage` contre `_breakThreshold`), avec limitation de
  cadence des coups (`_hitFrequency`, `_maxSwingHits`, `_activeHitDuration`).
  `_lastHitSourceForward` et une force de bascule finale sont déclarés ; « le
  dernier coup décide » reste une **hypothèse**. `REA-DECLARED` (métadonnées) /
  `REA-CONFIRMED` (bodies natifs du rapport 10) / `REA-UNKNOWN` (valeurs,
  formule, ordre runtime).
- **Chute = sections articulées, pas un seul corps rigide.** SOTF instancie un
  tronc fracturé ; `FallingTreeTrunkNetworkProxy` déclare 4 sections avec
  rigidbody/joint et un ensemble de drapeaux de rupture possédé par le serveur ;
  `FallingTreeDamage` convertit les collisions en dégâts (force, rayon, délai,
  masse/COM surchargés) et peut aussi endommager les structures
  (`ConstructionFallingTreeDamage`). La physique est désactivée une fois la
  chute stabilisée. `REA-DECLARED` ; seuils de joint, détection de stabilisation
  et durée de vie du proxy `REA-UNKNOWN`.
- **Cycle de vie du bois.** Chaîne déclarée : arbre debout (locator de monde) →
  travaillé (cellules retirées) → chute → tombé → grume détachable → porté →
  en main → candidat de pose (aucune identité propre) → placé (élément de
  structure). Les objets de monde persistés sont une **carte creuse** clé
  24 hex (id dérivé de la position, 96 bits) → petit entier (1 083 entrées dans
  la sauvegarde 1.0 : 1 082 valeurs `1`, une valeur `3`) ; le décodage de la clé
  en coordonnées est dérivé, pas prouvé. **Un élément placé ne garde aucune
  identité persistante** (quatre clés `ProfileID`, `Position`, `Rotation`,
  `LengthScale`). `REA-VERIFIED_LOCAL` (sauvegardes/métadonnées).
- **LOD et coût.** SOTF gère les arbres récoltables par LOD/billboard/HLOD,
  fusion de colliders au-delà d'un seuil et grilles de coupe à portée dédiée ;
  faire de chaque arbre un rigidbody + collider complet ne correspond pas à
  son profil de coût. `REA-DECLARED`.
- **Valheim : consommation et démontage.** Chaque `Piece` porte des exigences
  (`m_amount`, `m_recover`) ; `HaveRequirements` vérifie avant pose, la
  consommation suit la pose ; le démontage redonne des objets au sol (ou dans
  un conteneur de butin), avec `m_recover` et une division par 3 si la pièce
  n'a pas été posée par un joueur. Les stations vérifient portée horizontale
  (10 m + extensions), couverture de toit ≥ 0,7 et feu selon flags. La
  réparation restaure la santé sans consommer de matériaux dans ce chemin.
  `REA-CONFIRMED` (code), aucun runtime.
- **Subnautica 2 : contenu en bundles de data assets** — un objet existe comme
  `ItemType`, `Recipe`, `ScanData`, `DatabankEntry`, `StoryGoal`, `Dialogue`,
  `ConstructData`, `CuttableData`, etc. ; ajouter une ressource = ajouter des
  assets, pas de code. `REA-DECLARED` (noms/catégories).
- **Road to Vostok (Godot, étude historique)** : `ItemData` plat (61
  propriétés) → `SlotData` (état dynamique) → `Pickup` `RigidBody3D` →
  sauvegarde ; **la sauvegarde du personnage repart des enfants de l'UI**, ce
  qui est un contre-exemple à éviter (divergence UI/modèle = perte d'objet).
  175 `ItemData`, 20 armes, grille 8×12, poids de base 10 kg, tables de butin
  documentées ; aucun runtime, aucun FPS mesuré. `REA-VERIFIED_LOCAL`
  (inventaire historique).
- **Principe transverse de custodie** : séparer propriété, localisation,
  quantité, réservations, consommation engagée et stockage durable ; un aperçu
  n'est pas une autorité ; revalider quand le monde change ; gérer acceptation
  partielle, sources/puits explicites et annulation. `REA-INFERRED`.

## Sources exactes

- `REA-Game:games/sons-of-the-forest/analysis/10-native-harvesting.md`,
  `12-tree-harvest-architecture.md`, `18-timber-lifecycle.md`,
  `03-gameplay-systems.md`, `16-reusable-mechanisms.md`,
  `17-claim-evidence-levels.md`, `22-sotf-006-evidence-register.md`,
  `21-plans-persistence-and-scale.md`.
- `REA-Game:games/valheim/analysis/03-gameplay-systems.md` ;
  `REA-Game:games/subnautica-2/README.md`, `analysis/03-survival-crafting-progression.md`,
  `05-content-model-and-taxonomy.md`.
- `REA-Game:games/road-to-vostok/analysis/04-gameplay-interaction-audio.md`,
  `05-performance-and-authoring.md`, `08-claim-summary.md`.
- `REA-Game:research/systems/economy/resource-custody-and-construction.md` ;
  `REA-Game:research/reference-games/{0ad,openclonk,minetest-game}/`.

## Limites

- Aucune observation runtime ; valeurs de seuils, forces de bascule, masses,
  rendements et durabilités inconnues.
- SOTF : le mappage runtime hit→cellule, la règle de réveil des cellules
  internes, le rôle exact du `Value` sauvegardé et la formule de chute ne sont
  pas établis. Ne pas inventer de formule.
- Valheim : aucun détail de récolte d'arbres (hors périmètre construction), pas
  de valeurs de recettes.
- Subnautica 2 : structure/noms seulement ; payloads et valeurs fermés.
- Road to Vostok : rapport historique consolidé, pas de mesure runtime ; les
  nombres décrivent un build, ne sont pas des cibles.
- Aucune REA dédiée au **minage de gisements** (pierre/fer) n'existe ; seules
  des références génériques de ressources/craft existent.

## Implications pour Ostravon

État actuel (`dev` `a8121a8`, `OST-CODE`/`OST-DOC`) :

- `systems/harvesting/` : `physical_timber.gd` (contrat d'arbre `tree-v1`,
  `CHOPS_TO_FELL = 4`, grille de dommages `TrunkDamageGrid` 8 secteurs × 6
  bandes, capacité de cellule 4, zone `TRUNK_TOP = 2.4`, seuils souche/grume,
  masse de chute, charnière, outil requis `lab_axe`/`primitive_axe`, stock
  `lab_wood`, `DEFAULT_STOCK_INSTANCE_ID = 2001`), `tree_contract.gd`,
  `timber_surface.gd`, `timber_impact.gd`, `harvest_deposit.gd`,
  `harvest_transaction.gd` (`REACH_METERS = 2.5`, vérifications contexte/
  portée/visibilité, `harvest`/`recover`/`extract`), `harvest_feedback.gd`.
- `systems/primitive/` + `docs/PRIMITIVE_SURVIVAL.md` : profil
  `first_playable` (sac vide, 0 crédit, ni arme ni outil, capacité 12 000 g),
  branches mortes/buissons ligneux 2 coups → 2 puis 1 branches, pierres libres,
  plantes à fibres (4 fibres, retour 20 s), recettes JSON (corde, hache,
  pioche, établi), panneau K, quickbar/radial ; **le placement/usage de
  l'établi, le coffre et l'arc restent hors de cette étape**.
- `docs/TREE_CONTRACT.md` : un arbre récoltable = deux GLB (`intact`,
  `falling`) + manifeste `tree-v1` sans champ de gameplay ; ne pas dupliquer la
  vérité gameplay dans le manifeste. `docs/HARVESTABLE_TREES.md` (étude seule,
  **non implémentée**) : le manifeste V0.2 contient 380 pins décoratifs en
  MultiMesh, 6 `timber` `PhysicalTimber` complets, 40 pierres (36 colliders
  boîtes), 8 souches, 12 grumes, 12 dépôts ; **Option A recommandée** —
  réservoir borné de 12 arbres physiques, distance d'activation 30 m, état
  sérialisé par identifiant stable, masquage/duplication du MultiMesh à gérer,
  serveur gardant l'état de tous les arbres ; options B (collider léger promu)
  et C (cylindres mathématiques, rejetée car réécrit le contrat de portée).
- `systems/inventory/*`, `systems/crafting/*` (`CraftTransaction`,
  `RecipeCatalog`, recettes `recipes_primitive.json`) et
  `systems/merchant/*` (catalogue JSON, `MerchantEconomy` atomique) réalisent
  déjà la boucle locative collecte → sac → craft → vente/achat en solo.
  `OST-CODE`.
- La sauvegarde/reprise du monde et l'autorité réseau de la récolte ne sont pas
  établies dans les documents lus ; les travaux réseau d'Erwan (#91) sont hors
  périmètre et ne doivent pas être modifiés.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | Contrat `tree-v1`, grille d'entaille locale, abattage/chute, débit/récupération, transaction de récolte avec portée/LOS, dépôts finis, boucle primitive, craft atomique, marchand solo JSON, HUD/contexte, tests headless. `OST-CODE`/`OST-DOC`. |
| Partiellement implémenté | Persistance de l'état des arbres/dépôts par identifiant stable ; autorité réseau de la récolte ; budget forêt (seulement 6 `timber` physiques dans le lab) ; états visuels de coupe ; identité sol → portage → pièce. |
| Amélioration directement applicable | Formaliser un **registre d'identité stable** (arbre/dépôt/objet) et un test de conservation à travers récolte → sac → craft → marchand, sans modifier les règles de jeu ; documenter les états sauvegardables (aucun par index de liste anonyme). `BRIDGE-PROPOSAL` |
| Expérimentation nécessaire | Réservoir d'arbres à la demande (Option A) dans un lab isolé, avec N borné, identifiants stables, masquage MultiMesh ; mesurer coût réel avant d'étendre la forêt ; chute multi-sections autoritaire seulement si le besoin réseau est confirmé. |
| Incompatible avec l'architecture actuelle | Sauvegarde reconstruite depuis l'UI (contre-exemple Road to Vostok) ; absence d'identité persistante des éléments SOTF ; index de liste anonyme ; copier les seuils/forces/yields des jeux ; faire de chaque arbre un corps physique complet. |
| Intéressant à long terme | Réservoir `TimberStreamer` serveur-autoritaire (état par id, présentation client proche), sections articulées avec drapeaux serveur, carte creuse pour objets de monde ramassés, arbres liés aux structures/regrowth via locator id. |
| Insuffisamment documenté | Toutes les valeurs de jeu ; aucune REA sur le minage de gisements ; ordre/forces de chute ; regrowth runtime ; aucune mesure de coût du réservoir dans Godot. |

## Systèmes concernés

- `prototypes/fps-sandbox/systems/harvesting/*`,
  `systems/inventory/*`, `systems/crafting/*`, `systems/merchant/*`,
  `systems/primitive/*`, `systems/combat/combat_surface.gd`.
- `prototypes/fps-sandbox/labs/world_lab_v02/*` (`world_lab_v02.gd`,
  `world_lab_v02_generator.gd`, manifeste), `labs/world_lab/*`,
  `labs/harvesting_lab/*`, `assets/environment/forestry/*`,
  `assets/objects/*`, `tools/world_lab_v02/*`.
- Docs : `prototypes/fps-sandbox/docs/TREE_CONTRACT.md`,
  `HARVESTABLE_TREES.md`, `PRIMITIVE_SURVIVAL.md`,
  `PRIMITIVE_ASSET_CONTRACTS.md`, `MINING_DEPOSIT_ASSET_CONTRACT.md`,
  `MINING_CELL_DESTRUCTION.md`, `PHYSICAL_FRAGMENT_NOTES.md`,
  `INVENTORY_V2.md`, `MERCHANT_V01.md`, `TREE_CONTRACT.md`.
- Travaux locaux liés : `assets/animations/mining_pickaxe_v01/*` et labs
  `mining_motion_lab` / `mining_anim_lab` dans le worktree local
  `feat/animation-mining-v01` (sous `prototypes/fps-sandbox/` ; visuel
  seulement, aucune intégration gameplay).

## À consulter avant intervention

1. `docs/knowledge/workflows/animation-development.md` ou
   `workflows/construction-development.md` selon l'action
2. `docs/knowledge/domains/animation.md`, `character-rigging.md`,
   `inventory.md`, `environment.md`, `construction.md`
3. `docs/TREE_CONTRACT.md`, `docs/HARVESTABLE_TREES.md`,
   `docs/PRIMITIVE_SURVIVAL.md`, `systems/harvesting/physical_timber.gd`,
   `trunk_damage_grid.gd`, `harvest_transaction.gd`,
   `systems/crafting/craft_transaction.gd`
4. REA : `games/sons-of-the-forest/analysis/10`, `12`, `18`, `03` ;
   `games/valheim/analysis/03` ;
   `research/systems/economy/resource-custody-and-construction.md` ;
   `games/road-to-vostok/analysis/04`.

## Expérimentations recommandées (non obligatoires)

- **EXP-HAR-01** — Conservation : test headless de bout en bout récolte →
  sac → craft → vente/achat → rachat (ou dépôt) avec vérification des quantités
  et refus sans effet ; inclure sac plein, outil inadapté, portée/LOS échouée,
  dépôt épuisé. Critère : conservation exacte, aucune duplication.
- **EXP-HAR-02** — Réservoir d'arbres (étude Option A) : dans un lab isolé,
  simuler N=12 arbres actifs sur un manifeste de 380 pins, mesurer promotions/
  rétrogradations, coût CPU/tick et cohérence des identifiants ; **aucune
  activation dans le World Lab par défaut** avant décision et mesure.
- **EXP-HAR-03** — Identité stable : définir un schéma minimal (id de
  placement, état, grille d'entaille, stock) et tester sauvegarde→chargement→
  reprise ; refuser tout schéma qui dépend de l'ordre de liste.
- **EXP-HAR-04** — Chute responsable (si réseau) : comparer une chute
  mono-corps actuelle et un modèle multi-sections à drapeaux serveur sur un
  banc headless ; documenter les divergences client/serveur avant toute refonte.
