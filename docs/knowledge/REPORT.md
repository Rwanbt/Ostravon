# Rapport — Knowledge Bridge Ostravon V0.1

Date : 2026-12-18. Auteur : agent OpenCode (DeepSeek V4.1 Flash) pour Scott.
Statut : **livrable local en attente de revue de Scott, non poussé, non
fusionné**. Aucune nouvelle REA, aucun jeu lancé, aucun gameplay/asset/animation
modifié, aucune branche `main`/`dev` touchée, aucun contenu privé du Vault
recopié.

## 1. Périmètre et isolement

- Worktree isolé local de la branche `docs/knowledge-bridge-v01` (chemin non
  versionné, propre à chaque poste).
- Branche : `docs/knowledge-bridge-v01`, créée depuis `dev` `a8121a8`
  (`origin/dev`). Après les contrôles finaux, un commit local est créé sur cette
  branche ; aucun push, aucune fusion, aucune PR.
- Sources auditées : REA-Game `main` `b6cf471` (PR #34 fusionnée en squash en
  `b6cf471` ; tête distante `40d54cd` non modifiée) ; Ostravon `dev` `a8121a8`
  et worktrees locaux de `exp/construction-v01` `7f4997b`, `p015` `cef369c`,
  `p016` `438a994`, `b2` `ed79668`, `feat/animation-mining-v01` `d41c2e8`
  (assets/scripts non suivis), `exp/human-rig-factory-v02` `a8121a8`
  (docs/labs non suivis), `feat/environment-e01` `f635481`, branches World Lab ;
  Vault privé lu en lecture seule (PR #5 de migration identifiée comme
  fusionnée ; état local intact, aucune référence privée reproduite) ; travaux
  locaux hors dépôt (recherches historiques, installation RGB MoCap,
  production Asset Factory locale, projet P03) identifiés sans modification.
- OpenCode : `v2.6.4` (CLI et serveur, après mise à jour automatique depuis
  v2.6.3 pendant la validation finale), configuration globale
  `~/.config/opencode/opencode.json` non modifiée, MCP existants inchangés.
  Aucun paquet/dépendance payante ou base vectorielle ajoutée. Découverte
  effective de la skill `ostravon-knowledge` et de la commande `/knowledge`
  vérifiée en lecture seule via l'API locale le 2026-12-18 (voir §5).

## 2. Conflits de politique et arbitrages

1. **Confidentialité du Vault vs sources demandées.** L'instruction de police
   du Vault (2026-12-14) interdit de recopier veilles, méthodes, plans,
   stratégies, graphes de connaissances et consignes d'agents vers le dépôt
   public. La mission demandait d'utiliser le Vault comme source et de créer un
   Knowledge Bridge dans le dépôt. **Arbitrage retenu** : lecture seule du
   Vault pour comprendre l'état et les limites ; aucune citation ni synthèse
   privée recopiée ; statut des contrats/expériences non adoptés mentionné sans
   détail interne ; `SOURCE_REGISTRY.md` indique clairement cette frontière. Si
   Scott souhaite des éléments privés dans le bridge, ils doivent rester dans
   le Vault ou être explicitement déclassifiés avant publication.
2. **« Ce dépôt ne stocke jamais d'état de backlog projet » vs livrable
   « backlog d'exploitation ».** `BACKLOG.md` est donc un **index de
   propositions de connaissances**, pas une file de WorkItems ni un état de
   projet. Tout travail actionnable devra être créé dans l'autorité de travail
   du projet après revue.
3. **Travaux locaux non suivis/non fusionnés.** Les travaux P0.1.6.1, Animation
   Factory, Human Rig Factory et P03 ne sont pas publiés sur le dépôt distant ;
   les fiches le précisent à chaque fois (`worktree local`, non suivi/non
   fusionné). Les branches et PR de migration REA/Vault n'ont pas été touchées.

## 3. Livrables et fichiers

| Livrable mission | Fichier(s) |
| --- | --- |
| 1. Inventaire des connaissances disponibles | `docs/knowledge/INVENTORY.md` |
| 2. Matrice jeux/domaines/preuves | `docs/knowledge/CAPABILITY_MATRIX.md` (+ synthèse par domaine dans chaque fiche) |
| 3. Cartographie des connaissances applicables | `docs/knowledge/APPLICATION_MAP.md` + 11 fiches `domains/*.md` |
| 4. Knowledge Bridge fonctionnel | `docs/knowledge/INDEX.md`, `SOURCE_REGISTRY.md`, `domains/`, `workflows/` |
| 5. Intégration native OpenCode documentée | `docs/knowledge/OPENCODE_INTEGRATION.md`, `.agents/skills/ostravon-knowledge/SKILL.md`, `.opencode/commands/knowledge.md`, sections ajoutées à `AGENTS.md` et `prototypes/fps-sandbox/AGENTS.md` |
| 6. Backlog d'exploitation hiérarchisé | `docs/knowledge/BACKLOG.md` |
| 7. Résultats des scénarios de validation | `docs/knowledge/VALIDATION.md` (6 scénarios simulés) + `docs/knowledge/OPERATIONAL_VALIDATION_V01.md` (missions A/B/C) |
| 8. Connaissances manquantes | `docs/knowledge/GAPS.md` |
| 9. Recommandations pour les prochains chantiers | §7 ci-dessous + `BACKLOG.md` |
| 10. Rapport des modifications et décisions | ce fichier `docs/knowledge/REPORT.md` |

### Liste des fichiers créés

- `docs/knowledge/INDEX.md`, `SOURCE_REGISTRY.md`, `INVENTORY.md`,
  `CAPABILITY_MATRIX.md`, `APPLICATION_MAP.md`, `BACKLOG.md`,
  `OPENCODE_INTEGRATION.md`, `VALIDATION.md`, `OPERATIONAL_VALIDATION_V01.md`,
  `MAINTENANCE.md`, `GAPS.md`, `REPORT.md`.
- `tools/check_knowledge_bridge.py` (contrôle local portable : liens, chemins
  REA-Game, commit de référence, fichiers d'intégration, chemins machine).
- `docs/knowledge/domains/` : `construction.md`, `character-rigging.md`,
  `animation.md`, `locomotion.md`, `camera.md`, `gunplay.md`, `harvesting.md`,
  `environment.md`, `performance.md`, `inventory.md`, `networking.md`.
- `docs/knowledge/workflows/` : `construction-development.md`,
  `character-development.md`, `animation-development.md`,
  `movement-development.md`, `asset-development.md`.
- `.agents/skills/ostravon-knowledge/SKILL.md`.
- `.opencode/commands/knowledge.md`.

### Fichiers modifiés

- `AGENTS.md` : ajout en tête de la section « Ostravon — Knowledge Bridge
  (chargement contextuel à la demande) » (routage 9 étapes, source de vérité,
  interdictions).
- `prototypes/fps-sandbox/AGENTS.md` : ajout de la section « Knowledge Bridge
  (lecture à la demande) » avant « Développement du prototype » (pas de
  modification des règles de coffre, de code ou de commit existantes).

Aucun autre fichier du dépôt n'a été modifié. Aucun code GDScript, scène,
asset, animation, contrat JSON, test ou configuration globale n'a été touché.

## 4. Décisions prises

- **Bridge dans le dépôt Ostravon, pas dans REA-Game ni dans le Vault.**
  REA-Game reste project-neutral et source de vérité ; le Vault reste privé. Le
  bridge contient indexation, synthèse et application Ostravon, avec chemins
  logiques `REA-Game:…` et aucun corpus dupliqué.
- **Étiquetage de preuve homogène** (`REA-CONFIRMED`, `REA-DECLARED`,
  `REA-VERIFIED_LOCAL`, `REA-INFERRED`, `REA-PUBLIC`, `REA-UNKNOWN`, `OST-DOC`,
  `OST-CODE`, `BRIDGE-PROPOSAL`) pour ne pas confondre fonctionnalité publique,
  architecture analysée et proposition.
- **Intégration OpenCode minimale** : `AGENTS.md` (toujours chargé) + une skill
  générique de routage (chargée à la demande) + une commande `/knowledge` ;
  aucun agent par domaine, aucun MCP/base vectorielle supplémentaire, aucune
  modification de configuration globale. `.agents/skills` est la source native
  déjà utilisée par les skills du dépôt ; pas de miroir `.claude` pour éviter la
  duplication.
- **Backlog = candidats d'exploitation** hiérarchisés autour de la boucle
  actuelle (P0 : KB-01 diagnostic toiture, KB-02 conservation/identité, KB-12
  contrat data-driven ; P1 : KB-03, 04, 05, 07, 08, 09, 11, 14 ; P2 : KB-06,
  10, 13, 15). Aucun n'est un mandat de développement ; KB-15 (Action Forge /
  Mesh to Motion) est explicitement **non validé** et ne fige aucune adoption.
- **Validation documentaire** : 6 scénarios simulés (`VALIDATION.md`) et 3
  missions opérationnelles A/B/C (`OPERATIONAL_VALIDATION_V01.md`) ; volumes
  mesurés et comparés au corpus REA (~0,29–0,43 % pour les scénarios simulés,
  0,58–0,81 % pour les missions opérationnelles). Aucun test Godot n'a été
  lancé (Godot absent du `PATH` de la session) ; les résultats de tests cités
  sont ceux documentés dans le dépôt (`OST-DOC`), pas des exécutions de cette
  mission.
- **Maintenance** : procédure légère et détection des références obsolètes dans
  `MAINTENANCE.md` + `tools/check_knowledge_bridge.py` (stdlib uniquement, sans
  réseau, portable entre postes).
- **Décisions non figées** : contrat de toiture, schéma d'identité et de
  transactions, squelette de référence Human Foundation, adoption d'Action
  Forge, licences des ressources MoCap non vérifiées. Ces sujets restent des
  propositions ou des expérimentations à valider humainement.

## 5. Constats clés de l'audit

- **REA-Game** : 22 dossiers binaires, 92 références distantes, 16 familles de
  synthèses, 1 386 fichiers suivis, ~31,9 Mo de texte/données. Aucun jeu n'a
  été lancé : U33 (performance) = `U` partout ; aucune observation runtime.
- **Construction** : les deux références fortes (Sons of the Forest, Valheim)
  fournissent des architectures de placement/appuis/sauvegarde, mais aucune
  n'étudie la toiture modulaire ; les valeurs et formules de cascade manquent.
  Ostravon P0.1.6.1 (worktree local non fusionné) dispose d'un solveur pur, de
  refus structurés, de 48 profils dont 35 toiture, sans ressources, persistance,
  réseau ni support.
- **Rigging/animation** : le seul squelette structuré est Mirror's Edge ;
  Delta Force/Apex/Rogue/Bodycam donnent des surfaces ou des noms. Les mesures
  locales Human Rig Factory sont la connaissance la plus directement
  exploitable pour la prise en main et le masque haut du corps : le
  `AnimationTree` + filtre par os permet la main à 0,04° de la capture pendant
  que les cuisses suivent la marche, alors que les corrections procédurales
  P0.3.1 écrasent la capture (main droite 93,6° moyen) et que le clip mining
  n'est pas bouclé.
- **Locomotion/caméra/gun feel** : Titanfall 2 fournit l'algèbre/ordre/des
  valeurs de 2016 ; Mirror's Edge une architecture de traces/moves ; The Finals
  seulement un modèle et un kit de mesure (aucune constante) ; R6 une spec lean
  inférée ; Rogue un modèle de roll sans nombres ; Apex/Titanfall 2 des schémas
  de données/fields sans coefficients. Ostravon possède déjà une machine
  d'états complète et une prédiction réseau ; le principal manque est la
  **mesure** et les tests de cas limites, pas une mécanique absente.
- **Récolte/environnement/performance** : SOTF et Valheim cadrent le cycle de
  vie/les transactions ; Road to Vostok fournit des mécanismes Godot statiques
  (MultiMesh 600–813 lots, 46k–60k instances, billboards/ombres fusionnées) sans
  aucun FPS mesuré ; Ostravon a 380 pins MultiMesh mais seulement 6 arbres
  physiques et une étude Option A (réservoir 12 arbres/30 m) non implémentée.

### Contrôles finaux avant commit (2026-12-18)

| Contrôle | Résultat |
| --- | --- |
| Confidentialité Vault / données locales | Aucun contenu, chemin, version ou référence privée du Vault dans le bridge ; références Vault génériques uniquement. Aucun secret, token, email ou chemin machine dans `docs/knowledge/`, la skill ou la commande. |
| Portabilité Scott/Erwan | Chemins de travail remplacés par des libellés relatifs ou des noms de branches ; aucun chemin absolu de poste ; `tools/check_knowledge_bridge.py --strict` : 0 erreur, 0 avertissement (27 liens Markdown, 143 références REA-Game vérifiées). |
| Reproduction de code/assets externes | Aucun code, asset, clip ou valeur copiée ; seuls des faits abstraits, identifiants de champs et chemins de sources sont cités, avec renvoi à REA-Game. |
| Licences / niveaux de preuve | Distinction `REA-CONFIRMED` / `REA-DECLARED` / `REA-VERIFIED_LOCAL` / `REA-INFERRED` / `REA-PUBLIC` / `REA-UNKNOWN` / `OST-DOC` / `OST-CODE` / `BRIDGE-PROPOSAL` maintenue ; licences MoCap non vérifiées signalées (KB-14) ; Action Forge/Mesh to Motion non validés (KB-15). |
| Dépendance à la configuration globale OpenCode | Nulle : configuration globale `~/.config/opencode/opencode.json` non modifiée, MCP/plugins existants inchangés ; intégration uniquement via fichiers du dépôt (`AGENTS.md`, `.agents/skills/`, `.opencode/commands/`). |
| Découverte effective de la skill `ostravon-knowledge` | Vérifiée en lecture seule via l'API locale OpenCode (`GET /api/experimental/skill/ostravon-knowledge/file/SKILL.md` avec `location[directory]` = worktree) : le contenu de la skill est résolu. |
| Fonctionnement effectif de la commande `/knowledge` | Vérifié via l'API locale (`GET /api/command`) : la commande projet `knowledge` est listée avec sa description « Route une mission via le Knowledge Bridge Ostravon ». Aucune exécution de modèle/prompt n'a été lancée pour ce contrôle. |
| Duplication documentaire / cohérence AGENTS | Aucune copie du corpus REA (bridge = 28 fichiers Markdown, ~328 ko / ~82 k tokens estimés, soit ~1 % du corpus REA indexé) ; sections Knowledge Bridge cohérentes dans `AGENTS.md` et `prototypes/fps-sandbox/AGENTS.md`, vérifiées par le script. |
| Périmètre technique | Aucun gameplay, asset, animation, scène, contrat JSON ou test modifié ; aucune branche `main`/`dev` modifiée ; aucun push, PR ou fusion. |

## 6. Limites du livrable

- Validation **documentaire** uniquement ; aucun test Godot/headless exécuté
  ici ; les liens internes, chemins REA, portabilité, fichiers d'intégration et
  présence de la skill/commande ont été contrôlés (`tools/check_knowledge_bridge.py
  --strict` : 0 erreur, 0 avertissement ; API locale OpenCode en lecture seule).
- La matrice `REA-Game:docs/coverage-matrix.md` (18 jeux) date du 2026-12-09 et
  `research/domain-coverage-matrix.md` (88 références) du 2026-12-04 ; les 4
  jeux récents et les 4 références ajoutées sont notés séparément (`P*`/`U*`).
- Les travaux locaux REA/Ostravon non consolidés sont référencés tels quels,
  avec leur statut non suivi/non fusionné ; si Scott les déplace ou les
  fusionne, mettre à jour `SOURCE_REGISTRY.md` et les fiches.
- Aucune décision privée du Vault n'est recopiée : les statuts d'adoption
  restent à vérifier dans le Vault par l'agent avant d'agir.
- Les coûts (S/M/L) sont des ordres de grandeur de planification, pas des
  mesures.

## 7. Recommandations et prochaines étapes

1. **Revue de Scott** : relire `INDEX.md`, `CAPABILITY_MATRIX.md`,
   `BACKLOG.md` et `REPORT.md` ; arbitrer les propositions P0 (KB-01 diagnostic
   toiture, KB-02 identité/conservation, KB-12 contrat data-driven) et la
   question de confidentialité Vault/dépôt public.
2. **Commit local / publication** : le commit local est autorisé et réalisé sur
   `docs/knowledge-bridge-v01` après les contrôles ci-dessus ; aucun push,
   aucune PR, aucune fusion sans nouvelle validation humaine explicite.
3. **Chantiers à faible risque et fort rendement** : lancer d'abord les
   diagnostics/mesures sans changement de gameplay — EXP-CON-01/02 (toiture et
   refus), EXP-INV-01 (conservation), EXP-ENV-01 (baseline forêt), EXP-LOC-01
   (trace sprint-glissade), EXP-ANIM-01 (masque piochage), EXP-CAM-01 (contrat
   caméra) — en coordination avec Erwan pour tout fichier réseau/caméra/arme.
4. **Décisions humaines attendues (non figées)** : contrat de toiture, schéma
   d'identité/transactions, qualification des licences MoCap (KB-14), cible de
   squelette Human Foundation (KB-06), cadrage puis adoption éventuelle
   d'Action Forge / Mesh to Motion (KB-15, non validés), ouverture éventuelle du
   support structurel (KB-10) et du banc réseau (KB-13).
5. **Entretien du bridge** : suivre `MAINTENANCE.md` et lancer
   `python tools/check_knowledge_bridge.py --rea-root <checkout REA-Game>
   --strict` avant revue ; mettre à jour `SOURCE_REGISTRY.md` à chaque
   changement de commit de référence ou d'état de worktree ; n'ajouter les
   connaissances validées que dans la fiche domaine propriétaire ; ne jamais
   dupliquer le corpus REA-Game.

## 8. Rapport de confiance (synthèse)

- **Confiance : 8/10** — bon niveau pour l'indexation et la confrontation
  documentaire ; limitée par l'absence d'exécution de tests Godot et par les
  travaux locaux non suivis/non fusionnés dont l'état est daté.
- **Vérifié avec preuve** : versions/commits et volumes (commandes `git`,
  mesures de fichiers) ; chemins REA/Ostravon lus ; création du worktree isolé
  et absence de modifications hors périmètre (`git status` du worktree) ;
  configuration globale OpenCode inchangée ; contenus clés des REA citées.
- **Inféré / supposé** : interprétations de comportement des jeux provenant
  déjà de REA (`REA-INFERRED` conservées comme telles) ; coûts S/M/L indicatifs ;
  pertinence stratégique des propositions (à arbitrer par Scott/Erwan).
- **Non inspecté** : exécution runtime des jeux (interdite/non faite), tests
  Godot de ce dépôt (Godot hors `PATH`), code intégral de chaque système
  Ostravon (lecture ciblée des fichiers et docs clés), protocole #91 d'Erwan
  (hors périmètre, non touché), dépouillement exhaustif de chaque fichier des
  1 386 fichiers REA (cartographie et lecture ciblée des rapports de couverture,
  synthèses et sources de premier plan).
- **Actions irréversibles / risquées** : aucune ; worktree et branche isolés,
  commit local autorisé sur `docs/knowledge-bridge-v01`, aucun push/PR/fusion,
  aucune modification de gameplay/asset/animation.
- **Incertitudes P0/P1 restantes** : décisions humaines de publication et de
  confidentialité ; validation Godot des propositions expérimentales ; exactitude
  des branchements locaux non versionnés (signalés dans les fiches).
