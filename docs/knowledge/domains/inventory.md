# Inventaire, craft, commerce et économie — fiche connaissance

## Connaissances essentielles

- **Subnautica 2 : l'objet est un bundle de data assets par système.** Un même
  concept existe comme `DA_<Thing>_ItemType`, `_Recipe`, `_ScanData`,
  `_DatabankEntry`, `_StoryGoal`, `_Dialogue`, `_ConstructData`, `_CuttableData`,
  `_ResonatableData`, `_BioAbilityData`. Comptages : 328 types d'objets,
  106 recettes, 85 constructs, 422 scan datas, 442 entrées de databank,
  951 story goals, 56 bio-ability datas. Ajouter une ressource = ajouter
  quelques petits assets, sans code. `REA-DECLARED` (noms et comptages de data
  assets) ; aucun payload ni comportement runtime.
- **Road to Vostok (Godot 4.6.1, étude historique) : définition / instance /
  pose séparées, mais l'UI devient source de vérité de sauvegarde.**
  `ItemData` (61 propriétés : nom, type, poids, valeur, rareté, icône, grille,
  échelles d'attachement, usage, effets, durabilité, quantité, empilement,
  etc.) est partagé ; `SlotData` porte l'état dynamique (attachements imbriqués
  `nested`, stockage, condition, quantité, position d'optique, mode de tir,
  zoom, chambre, douille, état `Jammed`/`Frozen`, position/rotation de grille,
  slot) ; `Pickup` est un `RigidBody3D` gelé + mesh + collision + `slotData` ;
  `SaveCharacter` parcourt les enfants des grilles UI pour reconstruire les
  `SlotData` — **contre-exemple : toute divergence UI/modèle perd des objets**.
  Inventaire du build : 175 `ItemData` (31 furniture, 30 consumables, 17
  clothing, 16 attachments, …), 20 armes à feu, 3 couteaux, 4 grenades,
  grille 8×12 (96 cases de 64 px), poids de base 10 kg, 12 objets empilables,
  44 utilisables, 28 avec stockage, 16 `LootTable`. `REA-VERIFIED_LOCAL`
  (inventaire historique), aucun runtime.
- **Persistance et transactions (source-first) :** TrinityCore (identité
  persistante d'objet, file de modifications d'inventaire, composition de
  transactions, persistance monétaire), OpenSimulator (frontières de mutation
  d'inventaire persistant), `research/systems/economy/resource-custody-and-construction.md`
  (séparer propriété, localisation, quantité, réservations, consommation
  engagée, stockage durable ; aperçu ≠ autorité ; revalidation ; annulation).
  `REA-INFERRED`/source-first ciblé.
- **Économie/société :** BitCraft (marchés de ville, ordres, monnaie de guilde,
  claims/upkeep), Albion Online (trois carnets d'ordres, guildes, territoire,
  accès, réputation), EVE/PlanetSide/Foxhole (documentation) décrivent des
  schémas serveur-autoritaires à grande échelle ; ce sont des références
  d'architecture, pas des valeurs ni des prérequis pour la boucle actuelle.
- **Valheim / SOTF :** exigences de ressources (`m_recover`, drops au sol ou
  conteneur, /3 si non posé par joueur) ; SOTF `ItemInstance` + modules
  extensibles, sauvegarde en 32 documents versionnés avec ordre d'exécution ;
  objets de monde persistés individuellement (pas de quantité dans une pile
  sauvegardée). `REA-CONFIRMED`/`REA-VERIFIED_LOCAL`.

## Sources exactes

- `REA-Game:games/subnautica-2/README.md`,
  `analysis/03-survival-crafting-progression.md`,
  `05-content-model-and-taxonomy.md`.
- `REA-Game:games/road-to-vostok/analysis/04-gameplay-interaction-audio.md`,
  `08-claim-summary.md`, `05-performance-and-authoring.md`.
- `REA-Game:games/valheim/analysis/03-gameplay-systems.md` ;
  `REA-Game:games/sons-of-the-forest/analysis/16-reusable-mechanisms.md` (M10,
  M11), `18-timber-lifecycle.md`, `21-plans-persistence-and-scale.md`.
- `REA-Game:research/systems/economy/resource-custody-and-construction.md`,
  `albion-market-guild-and-territory.md`, `bitcraft-market-and-upkeep.md`,
  `contracts-and-industrial-observability.md`.
- Références : `trinitycore/`, `opensimulator/`, `0ad/`, `openclonk/`,
  `minetest-game/`, `flare-engine/`, `unciv/` (voir index).

## Limites

- Aucune observation runtime ; aucune donnée d'équilibrage (prix, poids,
  recettes, taux de butin) n'est une cible.
- Subnautica 2 : structure de données uniquement, payloads/valeurs fermés.
- Road to Vostok : rapport historique sans validation ; ses choix d'UI comme
  source de sauvegarde sont explicitement un anti-pattern.
- BitCraft/Albion : schémas déclarés, autorité serveur non observée ; ne pas
  les traiter comme implémentés ni comme nécessaires à la boucle actuelle.
- Aucune REA ne traite la boucle **craft → achat/vente** d'Ostravon ; la
  confrontation ci-dessous vient du code et des docs du dépôt (`OST-CODE`).

## Implications pour Ostravon

État actuel (`dev` `a8121a8`, `OST-CODE`/`OST-DOC`) :

- `systems/inventory/item_catalog.gd`, `inventory_container.gd` (capacité,
  poids, slots, identifiants d'instance, insertion/retrait/déplacement,
  transferts atomiques `transfer_to`, `transfer_stack_auto`,
  `transfer_item_auto`, `grant_resource_unit`), `inventory_quickbar.gd`,
  `inventory_tool_equipment.gd`, `inventory_world_drops.gd`, `item_models.gd`,
  `physical_resource_body.gd`, `world_item_field.gd`, `lab_items.json`.
- `docs/INVENTORY_V2.md` : grille 5×4 configurable, quickbar universelle 9
  cases (références d'instances réelles du sac, pas de copie), menu radial
  (clic molette/LB), un objet lié à une seule cellule, équipement outil/arme
  exclusif, dépôt par glisser hors inventaire, HUD présentationnel.
- `systems/crafting/recipe_catalog.gd` (`SCHEMA_VERSION 1`, stations `hands`/
  `bench`), `craft_transaction.gd` (`can_craft`/`craft` avec plan, consommation
  et placement atomiques), `recipes_primitive.json` ; `systems/merchant/`
  (`merchant_catalog.gd/.json` seule source des prix/stock/limites,
  `merchant_economy.gd` `quote`/`execute` atomiques, `merchant_shop.gd` PNJ
  fixe) ; `docs/MERCHANT_V01.md` indique commerce **solo uniquement** (la carte
  multijoueur n'instancie pas le marchand), stocks/limites validés, refus sans
  effet ; `docs/PRIMITIVE_SURVIVAL.md` : profil `first_playable` sans arme ni
  crédit, recettes corde/hache/pioche/établi, établi/coffre/arc hors étape.
- Les docs de reprise Construction Factory recommandent de réutiliser
  `ItemCatalog`, `InventoryContainer`, `CraftTransaction`, `PhysicalTimber`,
  `WorldItemField` plutôt que recréer un second système (`OST-DOC`, proposition
  privée à confirmer lot par lot).
- Écart clé avec les références : **identité stable et persistance** d'un objet
  de monde jusqu'à la pièce placée (SOTF perd l'identité à la pose ; Road to
  Vostok s'appuie sur l'UI) ; la boucle actuelle est locale/solo, sans
  persistance monde ni autorité serveur dans les docs lus.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | Modèle catalogue/instances/conteneurs, transferts atomiques, quickbar/radial, équipement outil/arme, dépôts au sol, craft data-driven atomique, marchand solo JSON avec devis/transaction/stock/limites, recettes primitive, tests. `OST-CODE`/`OST-DOC`. |
| Partiellement implémenté | Identité unifiée sol → portage → pièce placée → sauvegarde ; persistance des crédits/stocks/inventaire ; autorité serveur des transactions ; garde-fous anti-duplication au-delà des transactions atomiques locales. |
| Amélioration directement applicable | Ajouter un **test de conservation** (ledger) couvrant récolte → sac → craft → vente/achat → rachat/dépôt avec tous les refus sans effet ; documenter les schémas d'identifiants avant toute persistance. `BRIDGE-PROPOSAL` |
| Expérimentation nécessaire | Sauvegarde/reprise locale d'un inventaire + crédits + état de monde ; mesure du coût de transactions à N objets ; simulation de concurrence à deux joueurs sur un dépôt (serveur autoritaire, sans modifier le réseau d'Erwan). |
| Incompatible avec l'architecture actuelle | Reconstruire l'état depuis l'UI (Road to Vostok) ; créer un second inventaire/transport parallèle ; recopier les prix, poids, recettes ou tables de butin des jeux ; adopter BitCraft/Albion tels quels avant le besoin MMO. |
| Intéressant à long terme | Définition partagée en data assets par système (Subnautica 2) ; ordres/escrow/marché serveur-authoritaire (BitCraft/Albion) ; modules d'instance extensibles (SOTF) ; chaîne de sauvegarde par sous-système ordonné. |
| Insuffisamment documenté | Aucune REA sur une boucle craft+commerce complète ; aucun schéma de persistance de compte/stock ; aucune mesure runtime ; valeurs non pertinentes. |

## Systèmes concernés

- `prototypes/fps-sandbox/systems/inventory/*`,
  `systems/crafting/*`, `systems/merchant/*`, `systems/primitive/*`,
  `systems/harvesting/harvest_transaction.gd`,
  `systems/harvesting/physical_timber.gd`.
- `prototypes/fps-sandbox/ui/inventory/*` (`inventory_overlay.gd`,
  `inventory_hud.gd`, `inventory_item_slot.gd`, `inventory_theme.gd`),
  `ui/merchant/*`, `ui/crafting/*` ;
  `labs/inventory_lab/*`, `labs/merchant_lab/*`, `labs/world_lab_v02/*`.
- Docs : `docs/INVENTORY_V2.md`, `docs/MERCHANT_V01.md`,
  `docs/PRIMITIVE_SURVIVAL.md`, `docs/INVENTORY_WORLD.md`.

## À consulter avant intervention

1. `docs/knowledge/workflows/construction-development.md` ou
   `workflows/asset-development.md` selon le lot
2. `docs/knowledge/domains/harvesting.md`, `construction.md`, `networking.md`
3. `docs/INVENTORY_V2.md`, `docs/MERCHANT_V01.md`, `docs/PRIMITIVE_SURVIVAL.md`
4. `systems/inventory/inventory_container.gd`, `systems/crafting/craft_transaction.gd`,
   `systems/merchant/merchant_economy.gd`, `systems/inventory/world_item_field.gd`
5. REA : `games/subnautica-2/README.md`,
   `games/road-to-vostok/analysis/04` ; `trinitycore` ;
   `research/systems/economy/resource-custody-and-construction.md`.

## Expérimentations recommandées (non obligatoires)

- **EXP-INV-01** — Ledger de conservation : scénario headless avec quantités
  initiales connues ; enchaîner récolte, ramassage, dépôt/retrait, craft,
  vente, achat, refus (sac plein, fonds insuffisants, stock épuisé, recette
  invalide, mauvaise station) ; vérifier conservation exacte et absence d'effet
  partiel. Critère : solde conservation = 0, tous les refus sans mutation.
- **EXP-INV-02** — Schéma d'identité : lister les types (définition, instance,
  pile, objet de monde, pièce placée) et définir la clé stable qui relie une
  entité à travers les transitions ; vérifier qu'aucune étape ne dépend de
  l'ordre d'un tableau ou d'un nœud UI.
- **EXP-INV-03** — Persistance locale du couple inventaire/crédits + une
  récolte ; tester un redémarrage propre et un fichier corrompu (refus sans
  écrasement). Ne pas brancher le réseau dans ce lot.

## Ressources de principes UI et de conception (sélection P0 2026-12-22)

- **[Game UI Database](https://www.gameuidatabase.com/)** — base d'observation
  d'interfaces (inventaires, HUD, menus radiaux, construction, menus) :
  analyser les principes de lisibilité, hiérarchie et ergonomie sans reproduire
  les interfaces des jeux. **Conditions du site** : consultation humaine
  uniquement ; le contenu est explicitement interdit pour l'IA générative,
  l'apprentissage automatique et les initiatives crypto ; ne pas importer
  d'images ni automatiser l'ingestion.
- **[The Art of Game Design](https://schellgames.com/art-of-game-design)** —
  Jesse Schell, *A Book of Lenses* : cadres de questionnement sur les boucles,
  la motivation, la progression, les choix significatifs et l'expérience
  joueur. Utiliser uniquement des informations légalement accessibles ; ne pas
  reproduire le contenu protégé. À consulter pour la conception de la boucle
  inventaire/craft/économie et l'évaluation du ressenti, sans nouvelle mission
  ni refonte.
