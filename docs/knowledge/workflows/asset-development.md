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
- Pour les boucles de qualité, la gouvernance et les gates de sortie :
  `REA-Game:research/tooling/agent-quality-loops-2026/README.md` et
  `analysis/04-capability-comparison-and-reuse.md` (cible figée, critique en
  contexte séparé, gates déterministes, budgets/arrêt, humain) ;
  `REA-Game:research/tooling/ai-production-tools-2026/analysis/01-quality-loops-and-testing.md`,
  `10-target-architecture.md`, `12-backlog.md` ;
  `REA-Game:research/tooling/industry-ai-production/analysis/08-transfer-and-prioritisation.md`
  (allow-list d'export, gates de release, provenance). Ces surveys sont des
  références/qualifications, pas des outils adoptés ; ne pas créer de nouveau
  framework.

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

## 7. Références visuelles, baseline et validation proportionnée

Pour toute mission à forte composante visuelle (personnage, animation, arbre,
pièce de construction, matériau, environnement, interface, véhicule), appliquer
cette séquence sans créer de nouveau framework :

1. **Usage réel** : nommer le système et l'usage en jeu (qui le voit, à quelle
   distance, dans quel état, quelles interactions) avant de produire.
2. **Recherches et références existantes** : réutiliser les références, captures
   et travaux déjà présents (REA-Game, Vault via `OSTRAVON_VAULT_PATH`, labos et
   `docs/knowledge/`), sans repartir de zéro ni dupliquer les médias.
3. **Référence visuelle cible** : 1 à 3 références par critère observable
   (source ou jeu, version si connue, URL/chemin, date, observation factuelle,
   interprétation séparée, limites). Utiliser Noclip et The Level Design Book
   comme sources d'observation/pratiques, pas comme bibliothèques d'assets ;
   ne pas extraire de modèles, textures ou animations de jeux commerciaux.
4. **Baseline existante** : figer avant intervention au moins une capture
   comparable par angle/critère (résolution, caméra, distance, éclairage, pose)
   et un manifeste SHA-256 ; ne jamais modifier les fichiers de baseline.
5. **Critères de réussite observables** : écrire avant l'intervention les
   critères visuels et fonctionnels, les invariants techniques, la règle
   d'acceptation, le budget d'itérations et le validateur humain nommé
   (contrat Quality Loop existant si l'outil est disponible, sans nouveau
   framework).
6. **Outils adaptés** : sélectionner les outils après le besoin (Blender
   headless, ComfyUI, Material Maker en expérimentation ciblée, etc.) ; pour les
   valeurs PBR, Physically Based fournit des ordres de grandeur physiques de
   départ, jamais une direction artistique ni une obligation de copie.
7. **Production ou amélioration** : travailler dans un worktree/labo isolé,
   préserver les assets existants, conserver source, paramètres, empreintes et
   provenance.
8. **Comparaison référence/baseline** : reprendre les mêmes angles et conditions,
   comparer chiffres et captures avant/après ; une différence visuelle n'est
   pas automatiquement une amélioration.
9. **Validation technique** : import Godot, dimensions, pivots, collisions,
   LOD, sockets, matériaux, tests headless, absence de chemins absolus et
   d'artefacts non suivis.
10. **Validation artistique et fonctionnelle dans Godot** : recette visuelle et
    de ressenti par un humain nommé (OK/à améliorer/KO/Non testé) ; les tests
    automatiques ne valident ni l'aspect ni le plaisir d'usage.
11. **Preuves et décision humaine** : conserver captures/vidéo courte, mesures,
    manifestes, limites et décision humaine ; ne pas déclarer un asset réussi
    parce qu'il est seulement exportable, animé ou techniquement fonctionnel.

**Profondeur proportionnée** : pour un petit objet ou une variante mineure,
limiter le dispositif à une référence cible, une capture baseline légère, des
critères observables simples et une validation humaine rapide ; pour un asset
héros, une pièce structurelle ou un nouvel usage en jeu, appliquer la séquence
complète avec baseline et critique séparée. Ne pas transformer ce contrôle en
procédure disproportionnée.

**Rôles** : REA-Game reçoit des observations neutres sur les jeux étudiés ; le
Vault porte les intentions et décisions ; le dossier de mission porte les
preuves avant/après ; le Knowledge Bridge route les principes et sources sans
recopier le contenu privé.

**Références Quality Loop** : `REA-Game:research/tooling/agent-quality-loops-2026/README.md`
(cible figée, critique en contexte séparé, gates déterministes, budgets/arrêt,
humain) ; `REA-Game:research/tooling/ai-production-tools-2026/analysis/01-quality-loops-and-testing.md`,
`10-target-architecture.md`, `12-backlog.md` ; `docs/knowledge/QUALIFICATION_2026-12-21.md`
et `tools/quality_loop/` (garde-fous déterministes 0.2 testés hors CI, non
adoptés comme gate bloquant).

## 8. Provenance V3, maturité L0–L5 et porte de publication (adoption progressive, 21/12/2026)

- **Registre unique** : conserver `provenance.json` par asset et l'étendre en `schema_version: 3` (bloc `provenance`) ; ne pas créer de registre concurrent. Les fichiers V1/V2 existants sont préservés ; la migration vers V3 se fait uniquement lors de la création ou modification d'un asset, jamais en masse. Ne jamais inventer une origine, une licence ou une validation : l'inconnu reste `unknown`.
- **Origine normalisée** : `human_original`, `human_with_ai_assist`, `ai_generated_human_edited`, `ai_generated`, `licensed_third_party`, `mixed`, `unknown`.
- **Niveaux de maturité** (par version d'asset ; l'origine IA est orthogonale) : L0 placeholder · L1 prototype · L2 conformité technique · L3 validation artistique · L4 validation en jeu · L5 autorisation de publication.
- **Validations indépendantes et explicites** : `technical`, `artistic`, `in_game`, `publication` (statut, auteur, date, référence) ; aucune n'est déduite d'une autre ; le niveau effectif est le plus bas soutenu par les validations (fail-closed).
- **Disclosure** : `disclosure.bucket` (`none`, `pre_generated`, `live_generated`, `marketing`, `unknown`) ; origine IA ⇒ bucket requis avant publication externe ; `live_generated` exige une référence de garde-fous.
- **Voix** : `voice_rights` obligatoire avant publication externe (source `actor_contract` ou `stock_licence`, référence de contrat, `tts_allowed`, portée).
- **Profils de la porte** (`tools/provenance/publication_gate.py`, prototype non branché en CI, 56 assertions) :
  - `local_experiment` : traçabilité minimale et signalement des problèmes connus ; aucune exigence de maturité, de validation ou de placeholder ;
  - `dev_build` : compatibilité technique (échec technique bloquant, inconnu signalé), placeholders déclarés/autorisés admis, problèmes de licence signalés ;
  - `fp_internal` : assets fonctionnels pour le périmètre testé ; placeholders identifiés et **explicitement autorisés pour `fp_internal`** ; **aucune obligation de maturité L4/L5 ni de validation artistique définitive** ;
  - `external_publication` : licences compatibles, provenance complète, validations technique + artistique + en jeu requises, droits voix, disclosure IA applicable, autorisation explicite de publication.
  - **Les licences juridiquement incompatibles ou insuffisantes bloquent à tous les profils** : un usage interne n'est pas une autorisation d'utilisation.
- **Règle** : aucune nouvelle règle bloquante en CI commune sans revue spécifique ; tester sur fixtures isolées (`tools/provenance/test_publication_gate.py`). Aucun niveau n'est attribué automatiquement aux assets existants.
