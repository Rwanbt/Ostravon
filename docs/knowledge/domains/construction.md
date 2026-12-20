# Construction — fiche connaissance

## Connaissances essentielles

- **Deux familles de snapping coexistent dans les références.** Valheim attache
  des transforms enfants `snappoint` aux prefabs, apparie le point fantôme au
  point monde le plus proche dans **0,50 m** (recherche `OverlapSphere` 10 m),
  aligne en translation + yaw (pas de contrainte de normale) et laisse cycler
  manuellement les points. SOTF calcule des extrêmes, un axe d'accroche avec
  règle 45°, des quarts et des longueurs ; sa cible est un snapshot portant
  cible visée, cible éditée et **Support1..4**. `REA-CONFIRMED` pour les
  signatures/champs, `REA-DECLARED` pour SOTF.
- **Valheim valide par pipeline de statuts ordonnés**, pas par un test unique
  de pénétration : eau/sol, pente (`normal.y`), matériau, connexion requise,
  station/extension, zones privées, chevauchement joueurs, biome, etc. Le test
  `ComputePenetration > 0,2 m` n'existe que si `m_noClipping` est activé ; sinon
  seuls les flags et un garde-fou de chevauchement même-nom s'appliquent.
  L'aperçu et la pose partagent `UpdatePlacementGhost` ; chaque refus a un
  message. `REA-CONFIRMED` (code statique, aucun runtime).
- **SOTF sépare la cible, la décision et l'affichage.** Un `PhysicsCaster`
  produit un snapshot `TargetInfo` ; `ModuleProfileDatabase` choisit le module
  autorisé par l'objet tenu ; `IModule` gère l'action ; `PreviewManager` ne
  décide jamais. La construction existe en deux familles — assemblage libre
  d'éléments et recette/plan — reliées par un drapeau hybride déclaré.
  `REA-DECLARED` / `REA-INFERRED`.
- **Intégrité structurelle : deux modèles à ne pas confondre.**
  - Valheim : pas de graphe explicite persisté ; `WearNTear.UpdateSupport`
    interroge les voisins par `OverlapBox`, propage un **score scalaire** borné
    par un matériau (`maxSupport/minSupport/verticalLoss/horizontalLoss`),
    moyenne les paires de points d'appui séparés d'au moins 100°, remet le
    score au maximum au contact du terrain, et détruit sous `minSupport`. Le
    propriétaire ZDO calcule et réplique le scalaire ; le update est
    round-robin adaptatif (5–100 pièces/image visant ~1 s). Aucun prefab/valeur
    runtime n'est observé. `REA-CONFIRMED` (code), `REA-UNKNOWN` (valeurs,
    coûts réels).
  - SOTF : graphe d'appuis **typé par famille** (13 enums de directions), plus
    une grille de « superstructure » pour pièces/occlusion/navmesh. La
    résistance est un parcours borné `GetStructuralResistanceFactor(maxDepth)`
    lue comme un comptage à profondeur limitée ; **aucune formule de charge,
    masse ou moment n'est établie**. `REA-DECLARED` / `REA-INFERRED`.
- **Subnautica 2** édite par cellules + brosses, retourne des raisons de
  légalité énumérées, et couple électricité/inondation par compartiment.
  `REA-DECLARED` (noms de classes/champs), aucun comportement observé.
- **Identité et ressources.** Un élément SOTF placé et sauvegardé ne conserve
  **aucun identifiant persistant** (quatre clés `ProfileID`, `Position`,
  `Rotation`, `LengthScale` sur 1 782 éléments observés dans une sauvegarde) ;
  Valheim, à l'inverse, persiste des entités ZDO avec propriétaire/révisions
  mais son autorité est locale au propriétaire, pas serveur-MMO.
  `REA-VERIFIED_LOCAL` (sauvegarde) / `REA-CONFIRMED`.
- **Ressources et démontage.** Valheim vérifie les prérequis, pose, puis
  consomme (`HaveRequirements` puis `ConsumeResources`) ; le démontage redonne
  des objets au sol selon `m_recover` (quantité /3 si non posé par un joueur).
  La REA transverse insiste : séparer propriété, localisation, quantité,
  réservation, consommation engagée et stockage durable ; un aperçu n'est pas
  une autorité. `REA-CONFIRMED` / `REA-INFERRED`.

## Sources exactes

- `REA-Game:games/valheim/analysis/08-construction-placement.md` (placement,
  snapping, rotation, ghost, pipeline de validation) ; `09-structural-integrity.md`
  (score, perte matériau, pairs, cache, cascade, ZDO) ;
  `03-gameplay-systems.md` (ressources, démontage, réparation, stations) ;
  `05-persistence-and-networking.md` ; `07-unknowns-and-limitations.md` ;
  `11-experiment-protocol.md` (protocoles non exécutés) ;
  `13-coverage-and-closure.md`.
- `REA-Game:games/sons-of-the-forest/analysis/11-construction-architecture.md`
  (deux familles, service layout, TargetInfo, snap, édition, destruction) ;
  `19-placement-and-snapping.md` (chaîne de responsabilité, TargetInfo,
  branching, transformation) ; `20-support-editing-and-transformation.md`
  (graphe typé, résistance bornée, transformation) ;
  `18-timber-lifecycle.md` (identité perdue à la pose, sauvegarde) ;
  `21-plans-persistence-and-scale.md` ; `16-reusable-mechanisms.md` ;
  `17-claim-evidence-levels.md` ; `22-sotf-006-evidence-register.md`.
- `REA-Game:games/subnautica-2/analysis/10-base-construction-power-and-flooding.md`.
- `REA-Game:research/systems/economy/resource-custody-and-construction.md` ;
  `REA-Game:research/systems/netcode/synchronization-and-transaction-boundaries.md`.
- Références distantes utiles : `openclonk` (cycle de site de construction,
  revalidation du placement), `0ad` (extraction→portage→dépôt),
  `trinitycore` (identité persistante/transactions), `rust` (autorisation de
  construction, connectivité, upkeep — documentation publique).

## Limites

- **Aucune observation runtime** : pas de mesure de tolérance, de coût, de
  latence de cascade ou de sensation.
- Valheim : valeurs des prefabs (coûts, snap points, flags, matériaux) non
  décodées ; U04/U05/U08 non investigués ; protocoles `VH-EXP-01..13` non
  exécutés.
- SOTF : formules de stabilité, tolérances de snap, ordre de cascade simultanée,
  sémantique exacte du `Value` sauvegardé et mappage hit→cellule runtime
  inconnus ; seules des signatures et une sauvegarde 1.0 sont établies.
- **Aucune REA ne traite spécifiquement la toiture modulaire** (pentes,
  faîtages, noues, raccords) : la proposition P0.1.6/P0.1.6.1 est une
  connaissance locale Ostravon, pas une REA.
- Aucune compatibilité Godot mesurée dans REA ; les briques utiles sont des
  schémas abstraits (données JSON, solveur pur, pipeline de refus, requêtes de
  collision, transactions).

## Implications pour Ostravon

Sources locales (worktrees isolés, non poussés sauf mention) :
`exp/construction-p016` `438a994` (P0.1.6.1, contrat V3 `48` profils dont `35`
toiture), `exp/construction-p015` `cef369c` (trame axiale 2,00 m),
`exp/construction-v01` `7f4997b` (P0.1.4), `exp/construction-b2` `ed79668`
(kit pilote B.2) ; dans `ConstructionPlacement` : modes `SMART`/`GRID`/`FREE`,
codes de refus structurés (`OK`, `NO_TARGET`, `OUT_OF_REACH`,
`INVALID_PROFILE`, `UNSUPPORTED_SURFACE`, `NO_COMPATIBLE_ANCHOR`,
`NO_ANCHOR_IN_RANGE`, `COLLISION`), filtrage par socket ; `ConstructionState`
est un registre **en mémoire** (UID, pose/démontage) sans ressources,
persistance, réseau ni graphe d'appuis. `OST-CODE` / `OST-DOC`.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | Solveur de placement pur + codes de refus ; catalogue JSON profils/ancres ; modes intelligent/grille/libre ; rotation par profil ; radial ; libellés/sous-catégories toiture V3 ; pièces de base 13 + toiture V3 35 (`OST-CODE`). |
| Partiellement implémenté | Snapping par sockets paramétrés (pitch/portée) avec compatibilité ; joints toiture bornés ; collisions convexes ; preview/commit à confirmer comme strictement partagés dans le lab ; budget de collision de toiture. |
| Amélioration directement applicable | Formaliser un **inventaire de refus** unique (comme `Valheim.Player.PlacementStatus`) pour exposer/rendre testable chaque raison ; tester qu'aucun aperçu valide ne diverge d'un commit ; documenter les sockets incompatibles ; garder les tolérances comme données versionnées. (`BRIDGE-PROPOSAL`) |
| Expérimentation nécessaire | Diagnostic reproductible des écarts de joints 26°/45° et des refus pente/portée ; test de rejet de pose chevauchante hors joints ; validation humaine de la lisibilité du radial V2 ; si un support est ajouté, démarrer par un graphe borné à scores inspiré de Valheim **après** décision, avec protocole de cascade. |
| Incompatible avec l'architecture actuelle | Autorité propriétaire-local Valheim (ZDO) comme modèle MMO ; absence d'identité persistante des éléments SOTF ; snaps uniquement portés par la hiérarchie de prefabs sans table de rôles (Ostravon utilise des ancres JSON explicites) ; copier les valeurs matériau/coûts/tolérances des jeux. |
| Intéressant à long terme | Grille de superstructure (pièces/occlusion/navmesh) si le nombre de modules explose ; registre de modules extensible ; plans/sauvegardes par sous-système ordonnés ; prédiction client avec rejet par identifiant d'action. |
| Insuffisamment documenté | Toiture et snapping de toiture dans les REA ; ordre de cascade simultanée ; modèle de charge réaliste ; coût réel des requêtes convexes à grande échelle ; mesures runtime. |

## Systèmes concernés

- Branche `exp/construction-p016` (worktree local) :
  `prototypes/fps-sandbox/systems/construction/construction_placement.gd`,
  `construction_catalog.gd`, `construction_state.gd`, `construction_piece_factory.gd`,
  `construction_layers.gd`, `construction_profiles*.json` ;
  `labs/construction_lab/construction_lab_p0161.gd`, `construction_world_p0161.gd`,
  `construction_recipe_p0161.gd`, `construction_recette_p0161.tscn` ;
  `ui/construction/construction_radial*.gd` ; tests
  `tests/construction_p0161_test.gd`, `construction_radial_v2_test.gd`.
- `ConstructionLayers` fige les calques convenus `1/2/4/8/16/32/64`
  (monde/hitboxes/ressources/joueur/constructions/aperçu/débris) : ne pas
  modifier sans contrat/ADR (`OST-CODE`).
- `dev` `a8121a8` ne contient pas ces dossiers de construction expérimentale :
  toujours vérifier la branche/worktree avant de citer un chemin.

## À consulter avant intervention

1. `docs/knowledge/workflows/construction-development.md`
2. `docs/knowledge/APPLICATION_MAP.md` (§ Construction) et `BACKLOG.md`
3. Le contrat/README du worktree de construction courant
   (`README_P0161.md` pour P0.1.6.1) et les décisions privées à jour via
   `OSTRAVON_VAULT_PATH` (ne pas recopier le Vault dans le dépôt)
4. REA : `games/valheim/analysis/08`, `09`, `03` ; `games/sons-of-the-forest/analysis/19`, `20`, `11`, `18` ; `games/subnautica-2/analysis/10`
5. Tests de recette existants du worktree avant toute modification.

## Expérimentations recommandées (aucune n'est un mandat de développement)

- **EXP-CON-01** — Diagnostic toiture P0.1.6.1 : exécuter le test headless
  existant et ajouter une mesure d'écart visuel/collision pour pente 26° et 45°
  sur les appuis mur/poteau/poutre ; refus attendu pour pente ou portée
  incompatible. Critère : valeurs reproductibles, aucune régression des suites
  P0.1.1→P0.1.6.
- **EXP-CON-02** — Matrice de refus : tester chaque code `ConstructionPlacement`
  sur au moins un cas négatif et vérifier qu'aucun aperçu valide ne diffère du
  commit. Critère : correspondance 1:1 code/cas.
- **EXP-CON-03** — Inventaire d'identité : avant d'ajouter persistance/réseau
  à une pièce, vérifier que l'UID en mémoire survit à un cycle sauvegarde/load
  ou définir un identifiant stable dans le contrat ; ne pas adopter l'index de
  liste anonyme de SOTF.
- **EXP-CON-04** — Support minimal (plus tard, après décision) : prototyper un
  graphe borné de scores à données versionnées, mesurer le coût d'une passe sur
  N pièces et documenter le seuil de cascade. Ne pas présenter Valheim/SOTF
  comme un solver de charge.
