# Workflow — développement construction

Procédure pour toute mission construction, snapping, toiture, appuis,
démontage, construction modulaire ou ajout d'un objet constructible. Elle ne
crée aucune obligation de développer : un diagnostic ou un refus documenté est
un résultat valide.

## 1. Cadrer avant d'ouvrir un éditeur

- Lire `domains/construction.md`, `APPLICATION_MAP.md` § Construction et la
  fiche `BACKLOG.md` correspondante.
- Identifier le **worktree et le contrat courants** : `dev` `a8121a8` ne contient
  pas le lab de construction ; les expériences vivent dans des worktrees locaux
  isolés (branches `exp/construction-v01` P0.1.4, `exp/construction-p015`
  P0.1.5, `exp/construction-p016` P0.1.6.1, `exp/construction-b2` kit B.2).
  Ne jamais supposer qu'une branche `exp/construction-*` est fusionnée ou
  publiable.
- Lire le `README` et le contrat du worktree visé (ex. `README_P0161.md`,
  `construction_profiles_axis_v3_roof.json`), ainsi que les tests de recette.
- Vérifier l'état des décisions humaines dans le Vault privé si
  `OSTRAVON_VAULT_PATH` est disponible (lecture seule ; ne rien recopier dans
  le dépôt public). Ne pas toucher `main`, `dev`, les branches d'Erwan, le
  serveur DEV ni les autres worktrees (`git worktree list` d'abord).
- Créer si besoin un worktree + branche isolés depuis la base validée. Un
  contrat `proposed_experimental_not_adopted` reste non adopté tant qu'une
  décision humaine n'est pas enregistrée.

## 2. Vérifier les sources

- Lire les sections utiles de `REA-Game:games/valheim/analysis/08-construction-placement.md`,
  `09-structural-integrity.md`, `03-gameplay-systems.md` et
  `REA-Game:games/sons-of-the-forest/analysis/19-placement-and-snapping.md`,
  `20-support-editing-and-transformation.md`, `11-construction-architecture.md`,
  `18-timber-lifecycle.md`.
- Séparer explicitement : faits statiques `REA-CONFIRMED`, déclarations
  `REA-DECLARED`, inférences `REA-INFERRED`, inconnues `REA-UNKNOWN`.
- Ne pas importer de valeurs (matériaux, tolérances, coûts, rayons) ni de code ;
  ne pas inventer de formule de stabilité. Aucune REA ne traite la toiture
  modulaire : P0.1.6.1 est une proposition locale.

## 3. Examiner l'implémentation actuelle

- Lire `systems/construction/construction_placement.gd`,
  `construction_catalog.gd`, `construction_state.gd`,
  `construction_piece_factory.gd`, `construction_layers.gd`, les profils JSON.
- Vérifier : solveur pur sans dépendance scène ; codes de refus structurés
  (`OK`, `NO_TARGET`, `OUT_OF_REACH`, `INVALID_PROFILE`, `UNSUPPORTED_SURFACE`,
  `NO_COMPATIBLE_ANCHOR`, `NO_ANCHOR_IN_RANGE`, `COLLISION`) ; modes
  `SMART`/`GRID`/`FREE` ; ancres/sockets ; usage du même résolveur par l'aperçu
  et le commit ; `ConstructionState` en mémoire (UID seulement) ; absence de
  ressources/persistance/réseau/support dans l'état actuel.
- Calques convenus `ConstructionLayers` : `1` monde, `2` hitboxes, `4`
  ressources, `8` joueur, `16` constructions, `32` aperçu, `64` débris. Ne pas
  les modifier sans décision/contrat.
- Localiser les tests applicables (`tests/construction_p0161_test.gd`,
  `construction_radial_v2_test.gd`, régressions `construction_p016/p015/p014/
  p013/p012/p011_lab_test.gd`, tests de rendu).

## 4. Concevoir l'intervention minimale

- **Diagnostic** (ex. snapping de toiture) : reproduire d'abord un écart
  mesurable (espace visuel/collision, refus de pente/portée, ancre choisie) via
  un test headless ou une scène de revue ; ne corriger qu'après avoir nommé la
  cause.
- **Correction de placement** : privilégier une donnée de profil versionnée
  (ancre, socket, tolérance bornée) et le solveur pur ; garder un motif de refus
  unique ; si le contrat change, incrémenter sa version et conserver les
  fichiers de contrat antérieurs (v1/v2/v3) sans les réécrire.
- **Nouvel objet constructible** : ajouter un profil JSON (rôle, catégorie,
  boîte/forme, ancre, pivots, collision, paramètres de rotation/grille) ;
  ajouter le visuel/collider via la factory ou un asset conforme au contrat
  d'asset ; si la couche inventaire/craft existe pour ce lot, déclarer la
  recette et les exigences dans les catalogues concernés (pas de prix codés en
  dur) ; ajouter le cas à une scène de recette et aux tests. Ne pas modifier un
  profil existant si cela change ses dimensions sans revue.
- **Support/intégrité** : ne pas l'implémenter dans un lot de snapping ; exiger
  une décision et un protocole dédié (graphe borné, scores versionnés, budget
  par passe, cascade testée). Un modèle de charge n'est soutenu par aucune REA.
- **Ressources/persistance/réseau** : n'ajouter qu'après contrat explicite
  (identité stable, transaction atomique, vocabulaire de commandes/révisions
  existant). Ne pas créer un second système parallèle ; réutiliser
  `InventoryContainer`, `CraftTransaction`, `ItemCatalog`, `WorldItemField`.
- Éviter : toute modification hors périmètre, les valeurs magiques, les
  dépendances scène→solveur inversées, la duplication d'un résolveur.

## 5. Tester

- Lancer les tests headless du worktree avec `--fixed-fps 60` ; lancer les
  régressions P0.1.1→P0.1.6.1 + radial + lab ; lancer le test de rendu réel si
  le visuel change et si Godot est disponible.
- Consigner commandes exactes, nombre de réussites/échecs et limites (ne jamais
  prétendre un test exécuté s'il ne l'a pas été).
- Vérifier les cas négatifs : mauvaise pente, mauvais socket, portée
  insuffisante, collision, appui manquant, démontage ciblé, pièce orpheline.
- Faire remplir une recette humaine (grille OK/À améliorer/KO/Non testé) pour
  tout changement visuel ou d'ergonomie ; les tests automatiques ne prouvent
  pas le ressenti.

## 6. Documenter et clôturer

- Mettre à jour le contrat/README du worktree, les commandes, les captures et
  les limites ; mettre à jour `docs/knowledge/domains/construction.md` seulement
  si un fait Ostravon validé change (pas pour une hypothèse).
- Ne pas copier de contenu privé du Vault dans le dépôt public.
- Laisser les autres worktrees/PR intacts. Présenter le diff et les résultats à
  Scott ; ne pousser, fusionner ou publier qu'avec autorisation explicite.

## 7. Interfaces, lisibilité et principes de conception (sélection P0 2026-12-22)

- Pour les interfaces de construction, menus radiaux, inventaire associé et
  HUD, consulter **[Game UI Database](https://www.gameuidatabase.com/)** comme
  référence d'observation humaine des principes (hiérarchie, lisibilité,
  prompts, transitions) ; ne pas reproduire les interfaces des jeux et
  respecter les conditions du site (pas d'IA générative/ML, pas d'ingestion
  automatique).
- Pour la boucle de jeu, la motivation et les choix significatifs, consulter
  **[The Art of Game Design](https://schellgames.com/art-of-game-design)** de
  Jesse Schell via des informations légalement accessibles ; ne pas reproduire
  le contenu protégé. Ces principes éclairent la recette humaine, sans créer
  de nouvelle mission ni modifier le gameplay.
