# Workflow — développement et intégration d'assets

Pour toute mission asset : personnage, arbre, pièce de construction, matériau,
environnement, outil, arme ou pipeline d'import. **La présente mission
Knowledge Bridge ne modifie aucun asset** ; ce workflow encadre les missions
futures.

## 1. Cadrer le contrat et la provenance

- Lire le workflow du domaine consommateur (`construction-development.md`,
  `character-development.md`, `animation-development.md`,
  `movement-development.md`) et la fiche domaine correspondante.
- Identifier le contrat applicable (chemins relatifs à
  `prototypes/fps-sandbox/` sauf mention contraire) :
  `docs/TREE_CONTRACT.md` (arbre `tree-v1`),
  `docs/PRIMITIVE_ASSET_CONTRACTS.md`, `docs/MINING_DEPOSIT_ASSET_CONTRACT.md`,
  `docs/CHARACTER_ASSETS.md` et `assets/characters/human/README.md`,
  `assets/**/CREDITS.md`, contrats Asset Factory/Construction Asset Factory
  disponibles dans le dépôt/privé.
- Principe : **le manifeste d'asset porte la géométrie, les matières, les
  pivots, sockets et topologie ; le gameplay reste dans les catalogues de jeu**.
  Un champ de gameplay dans un manifeste crée une seconde source de vérité.
- Localiser les productions existantes (ex. dossier local Asset Factory hors
  dépôt, projets B.1/B.2) sans les modifier. Vérifier licence et provenance avant tout
  ajout (`research/license-registry` pour REA ; crédits locaux pour Ostravon) :
  CC0/CC-BY/propriétaire, notices, poids de modèles, outils GPL en processus
  séparé. Aucun asset/code propriétaire de jeu étudié.

## 2. Vérifier les sources de connaissance

- Consulter `REA-Game:games/road-to-vostok/analysis/03-assets-terrain-rendering.md`
  et `05-performance-and-authoring.md` (inventaire, budgets triangles, arbres
  optimisés, pivots base, échelle m, conventions) ;
  `games/sons-of-the-forest/analysis/12-tree-harvest-architecture.md` et
  `16-reusable-mechanisms.md` (LOD/billboards/HLOD, surfaces de coupe) ;
  `games/mirrors-edge/analysis/13`, `15`, `16` (clips, notifies, contacts) ;
  `games/subnautica-2/README.md` (données par système) ; références
  `gltf-transform` (graphe de dépendances, déduplication, validation export),
  `meshoptimizer` (LOD/simplification), `OpenUSD`, `Terrain3D`,
  `godot-voxel-tools`.
- Ne reprendre que des **principes abstraits** (unités, pivots, contrats de
  nommage, LOD, séparation des données), jamais des maillages, textures,
  valeurs, noms d'assets ou chemins propriétaires. Distinguer `REA-CONFIRMED`,
  `REA-VERIFIED_LOCAL`, `REA-DECLARED`, `REA-PUBLIC`, `REA-UNKNOWN`.

## 3. Définir le contrat avant de produire

- **Arbre récoltable** : deux GLB (`intact`, `falling`) + manifeste `tree-v1` ;
  pivot au sol, unités m, orientation Godot documentée, `standing_trunk`,
  indices de surfaces, anneaux/secteurs, hauteur/rayon/zone de coupe, offset du
  centre physique en chute ; pas de champ de gameplay ; aucune dépendance de
  chemin d'asset dans `PhysicalTimber`/`TrunkDamageGrid`/`TimberSurface`
  (`TREE_CONTRACT.md`).
- **Pièce de construction** : profil JSON (rôle, catégorie, boîte/forme,
  ancres/sockets, pivots, collision, dimensions), visuel/collider séparés des
  données logiques ; si le contrat de toiture est retenu, respecter portée,
  pente et sockets paramétrés ; pas de coordonnées de gameplay dans le GLB.
- **Personnage** : squelette 53 os cible (proposition), 4 influences max,
  poids normalisés, orientations/axes, morphs éventuels, sockets d'équipement
  sans offsets de prise codés dans le mesh ; licence CC0 du GLB vérifiée.
- **Environnement/matériau** : PBR (albédo/normale/rugosité/métal/AO), échelle
  métrique, résolution justifiée, LOD/budget triangle, nommage, crédits ;
  éviter les textures propriétaires ou non créditées.
- **Animation** : clip source conservé séparé, noms de pistes documentés,
  métadonnées de provenance (capture, outil, licence), événements/notifies
  si contrat.

## 4. Produire et intégrer dans un worktree isolé

- Créer un worktree/branche isolés ; ne jamais écraser un asset source ou une
  production existante (B.1/B.2). Les dérivés portent un nom/version explicites.
- Outils autorisés/licences : consigner versions, commandes, paramètres,
  empreintes SHA-256 des entrées/sorties. Ne pas utiliser d'outil payant ou non
  licencié sans décision.
- Vérifier l'import Godot (scène/GLB, matériaux, collisions, LOD, sockets),
  l'absence de chemins absolus, les métadonnées `.uid`/`.import` suivies et
  `.godot/` ignoré.
- Mettre à jour les crédits/licenses et le manifeste/contrat ; supprimer les
  fichiers temporaires non suivis (pas de cache, pas d'archive téléchargée).

## 5. Valider et mesurer

- Tests de contrat existants (`tree_contract_test.gd`,
  `primitive_asset_integration_test.gd`, tests de rendu/lab concernés, suites
  construction/character) ; tests headless avec `--fixed-fps 60`.
- Mesures : nombre de triangles, taille fichiers, draw calls, mémoire textures,
  temps d'import, coût scène (voir `tools/measure_primitive_assets.gd` et
  `docs/material-evidence/*.json` comme exemples de format) ; comparer aux
  assets existants sans inventer de budget.
- Captures visuelles + recette humaine (OK/À améliorer/KO/Non testé) ; les
  tests automatiques ne valident pas l'aspect ni le ressenti.
- Vérifier l'absence de régression des suites transverses et la propreté du
  diff (`git status`).

## 6. Documenter et clôturer

- Documenter provenance, licences, commandes de régénération, limites,
  métriques et décisions ; mettre à jour la fiche domaine si un fait validé
  nouveau est établi (ex. contrainte de topologie, budget mesuré).
- Ne pas copier le contenu privé du Vault dans le dépôt public. Présenter à
  Scott avant commit/push/merge ; aucune publication sans autorisation.

## 7. Provenance V3, maturité L0–L5 et porte de publication (proposition 21/12/2026)

- **Registre unique** : conserver `provenance.json` par asset et l'étendre en `schema_version: 3` (bloc `provenance`) ; ne pas créer de registre concurrent. Les champs v1/v2 restent inchangés. Un asset non migré reste `origin: unknown`, `maturity: unclassified`, licence `unknown` — ne jamais déduire l'origine ou la maturité depuis `template` ou `sha256`.
- **Origine normalisée** : `human_original`, `human_with_ai_assist`, `ai_generated_human_edited`, `ai_generated`, `licensed_third_party`, `mixed`, `unknown`.
- **Niveaux de maturité** (par version d'asset ; l'origine IA est orthogonale) :

| Niveau | Sens | Condition |
| --- | --- | --- |
| L0 | Placeholder | Déclaré `placeholder`, autorisé explicitement pour les profils ciblés (`authorized_for`), exclu des exports publics |
| L1 | Prototype | Non validé techniquement ni artistiquement |
| L2 | Conformité technique | Validation technique `pass` (contrôles outil + import Godot) |
| L3 | Validation artistique | Validation artistique humaine nommée `approved` (en plus de L2) |
| L4 | Validation en jeu | Validation en jeu `pass` dans une scène/build (en plus de L3) |
| L5 | Autorisation de publication | Autorisation explicite `authorized` avec portée (`fp_internal`, `external_publication`, …), approbateur et date (en plus de L4) |

- **Validations indépendantes et explicites** : `technical`, `artistic`, `in_game`, `publication` ; chaque statut porte auteur/date/référence ou reste `unknown`. Aucune validation n'est déduite d'une autre ; le niveau effectif est le plus bas soutenu par les validations (fail-closed).
- **Disclosure** : `disclosure.bucket` (`none`, `pre_generated`, `live_generated`, `marketing`, `unknown`) ; origine IA ⇒ bucket requis avant publication externe ; `live_generated` exige une référence aux garde-fous. Les règles Steam actuelles sont dans `REA-Game:research/tooling/industry-ai-production/analysis/07-steam-disclosure-and-provenance.md`.
- **Voix** : `voice_rights` obligatoire avant publication externe d'un asset vocal (source `actor_contract` ou `stock_licence`, référence de contrat, `tts_allowed`, portée).
- **Profils de la porte de publication** (`tools/provenance/publication_gate.py`, prototype non branché en CI) :
  - `local_experiment` : ne bloque jamais ;
  - `dev_build` : bloque seulement les licences bloquantes ; placeholders autorisés pour `dev_build` admis ; inconnues = avertissements ;
  - `fp_internal` : pas de placeholder, licence non inconnue, L4 soutenu (technique + artistique + en jeu), autorisation couvrant `fp_internal` ;
  - `external_publication` : L5, validations complètes, authorisation `external_publication`, disclosure et droits voix.
- **Règle** : aucune nouvelle règle bloquante en CI commune sans décision ; tester d'abord le schéma et la porte sur fixtures isolées (`tools/provenance/test_publication_gate.py`).
