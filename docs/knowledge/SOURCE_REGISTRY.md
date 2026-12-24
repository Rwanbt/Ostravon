# Source registry — versions, branches et périmètre

État de l'audit initial : **2026-12-18** ; mise à jour Knowledge Bridge V0.2 :
**2026-12-20** ; consolidation opérationnelle et examen des commits REA #38–#42 :
**2026-12-22**. Les chemins `REA-Game:<chemin>` désignent la racine du dépôt
REA-Game ; les chemins entre backticks sans préfixe désignent le dépôt
Ostravon. Aucune source REA n'a été modifiée par le bridge.

## 1. REA-Game (source de vérité technique)

| Élément | Valeur constatée |
| --- | --- |
| Dépôt | `Rwanbt/REA-Game`, branche `main` locale et `origin/main` = `9eae60d9c281de48102be69c9db3dc8dc1b7d503` (2026-12-22, après examen des commits #38 à #42) |
| Commits #38–#42 (revus le 2026-12-22) | Agent Quality Loops 2026 (`46467bd`), AI Production Tooling 2026 (`3cc1d8d`), Industry AI Production (`38db653`), World Production Pipeline (`8445a57`), expérience aveugle 3D (`9eae60d`) : qualification documentaire et probes bornés, sans décision d'adoption. |
| PR #36 (GRB-002) | Fusionnée le 2026-12-20 (`1c4bba3`) : dossiers Ghost Recon Breakpoint GRB-001/GRB-002, Wildlands et synthèse open-world ; 83 fichiers, 10 022 ajouts. |
| PR #37 (OST-TECH-01) | **Fusionnée en squash** le 2026-12-20 (`4aa0f48`) : dossier `research/tooling/technology-ecosystem-2026/` (26 entrées, audit natif Godot 4.7.2/4.8, licences/sécurité, protocoles) et lien dans `research/README.md`. |
| PR #38 (Quality Loop) | **Fusionnée en squash** le 2026-12-21 (`46467bd`) : `research/tooling/agent-quality-loops-2026/` (Dream Loop amont et fork `kvnloo`, Godot Agent Kit, GodotMaker ; ponts d'observation, critère/arrêt, gates, limites, licences). |
| PR #39 (outils IA) | **Fusionnée en squash** le 2026-12-21 (`3cc1d8d`) : `research/tooling/ai-production-tools-2026/` (21 outils/candidats, licences, coûts, architecture cible, protocoles P1-P6). |
| PR #40 (IA industrielle) | **Fusionnée en squash** le 2026-12-21 (`38db653`) : `research/tooling/industry-ai-production/` (inZOI/KRAFTON, Mockingbird, gouvernance des assets, Embark audio, PUBG Ally/NVIDIA ACE, dialogues dynamiques, règles Steam, provenance). |
| PR #41 (production du monde) | **Fusionnée en squash** le 2026-12-21 (`8445a57`) : `research/tooling/world-production-pipeline/` (outils, géodonnées, licences, Terrain3D, workflows A/B/C, sondes exécutées, identités). |
| PR #42 (expérience 3D aveugle) | Fusionnée le 2026-12-21 (`9eae60d`) : enregistrement de l'expérience aveugle trois protocoles sur un asset 3D articulé et de ses limites ; aucune adoption. |
| Volume audité (repère initial 2026-12-20) | 1 505 fichiers suivis, dont **1 412 fichiers texte/données suivis** (Markdown/JSON/JSONL/TXT/YAML/CSV) = 33 884 005 octets, soit ~8,47 M de tokens estimés (÷4). Le reste = scripts, tests, templates, bundles gzip. |
| Dossiers binaires (`games/`) | **23** jeux, dont Albion Online, Apex Legends, ARC Raiders, Assetto Corsa Rally, Bodycam, Death Stranding 2, Delta Force, Delta Force Mobile, Farlight 84, GTA V Enhanced, inZOI, Mirror's Edge, MotoGP 25, Rainbow Six Siege, Road to Vostok Demo, ROB RUN, Rogue Company, Satisfactory, Sons of the Forest, The Finals, Titanfall 2, Valheim. |
| Références distantes (`research/reference-games/`) | **94** dossiers (source-first, documentation publique ou outillage), dont Ghost Recon Breakpoint, Ghost Recon Wildlands et `technology-ecosystem-2026`. |
| Synthèses transverses (`research/systems/`) | 16 familles : ai, audio, climate, content, economy, fps, gameplay, input, netcode, performance, rendering, runtime, session, vehicles, world-simulation (+ README et synthèses associées). |
| Méthode | `REA-Game:docs/evidence.md` (Observed/Derived/Inferred/Unknown) ; `REA-Game:skills/rea-game-research/SKILL.md` v1.1.0 (maturité M0-M6) ; `REA-Game:docs/coverage-matrix.md` (18 jeux × U01-U36, arrêté 2026-12-09) ; `REA-Game:research/domain-coverage-matrix.md` (snapshot 2026-12-04 de 88 références × 36 domaines ; 92 dossiers présents au 2026-12-18, la matrice n'a pas été régénérée). |
| Limite structurante | **Aucune observation runtime** : aucun jeu n'a été lancé. U33 (performance/mémoire) = `U` pour les 18 jeux de la matrice ; aucune mesure de frame time, latence ou trafic. Les dossiers récents (Sons of the Forest, Valheim, Road to Vostok, Rogue Company) fournissent leur propre rapport de couverture et ne sont pas dans la matrice 18 colonnes. |
| Règle de transfert | `REA-Game:docs/ostravon-transfer.md` et `REA-Game:docs/reuse-and-originality.md` : mécanisme abstrait uniquement, jamais de code/assets/valeurs copiés ; `REA-Game:research/license-registry.json` fait foi pour les licences. |

### Fichiers REA-Game de premier niveau utiles

- Navigation : `REA-Game:docs/game-research-navigation.md`, `REA-Game:games/INDEX.md`,
  `REA-Game:research/reference-games/index.md`, `REA-Game:research/evidence-navigator.md`.
- Méthode et limites : `REA-Game:docs/coverage-matrix.md`,
  `REA-Game:research/domain-coverage-matrix.md`, `REA-Game:docs/what-is-missing.md`,
  `REA-Game:docs/analysis-tiers.md`, `REA-Game:docs/profiling-plan.md`,
  `REA-Game:docs/authority-and-repacks.md`.
- Transverse : `REA-Game:research/systems/README.md`,
  `REA-Game:research/systems/ostravon-transfer-candidates.md`,
  `REA-Game:research/systems/fps/ostravon-reference-matrix.md`.
- Outillage et environnements (V0.2) :
  `REA-Game:research/tooling/technology-ecosystem-2026/README.md`,
  `registry.json`, `analysis/05-native-godot-4-7-2-audit.md` et
  `analysis/06-licenses-security-and-protocols.md`.
- GRB-002 (V0.2) :
  `REA-Game:research/reference-games/ghost-recon-breakpoint/analysis/grb-002/00-executive-summary.md`
  et `07-production-methods-and-tools.md` (méthodes proposées, pas mesures de
  performance).
- Outillage complémentaire examiné le 22/12/2026 (commits #38–#42) :
  `REA-Game:research/tooling/README.md`,
  `REA-Game:research/tooling/world-production-pipeline/README.md` (géodonnées
  IGN/LiDAR/BD TOPO, génération procédurale, intégration Godot/Terrain3D,
  identité/migration ; sondes bornées, aucun benchmark de jeu),
  `REA-Game:research/tooling/agent-quality-loops-2026/README.md`,
  `REA-Game:research/tooling/ai-production-tools-2026/README.md` et
  `REA-Game:research/tooling/industry-ai-production/README.md` (qualifications
  source-first et gouvernance ; aucune adoption décidée).

## 2. Ostravon (code, contrats et expérimentations)

Branche d'intégration : **`dev` = `a8121a8c1d0a4717929ffcb6bcb98b61b2a8e121`**
(= `origin/dev`, 2026-12-14). `main` local/origin = `b9587c2` (checkpoint plus
ancien). La branche du présent livrable est `docs/knowledge-bridge-v01`, créée
depuis `dev` dans un worktree isolé local (chemin non versionné, propre à
chaque poste ; ne pas citer de chemin absolu dans les documents).

| Source | Branche / commit | Statut au moment de l'audit | Usage dans le Knowledge Bridge |
| --- | --- | --- | --- |
| Branche `dev` (worktree local) | `dev` `a8121a8` | 6 fichiers modifiés préexistants (`.import`, `default_bus_layout.tres`) **non touchés** | Référence du code actuel : `prototypes/fps-sandbox/{player,systems,labs,network,ui,tests}/`, docs `prototypes/fps-sandbox/docs/` |
| Branche `exp/construction-v01` (worktree local) | `7f4997b` | propre | P0.1.4 (lab, solveur) |
| Branche `exp/construction-p015` (worktree local) | `cef369c` | propre | P0.1.5, contrat trame 2,00 m (`construction_profiles_axis_v1.json`) |
| Branche `exp/construction-p016` (worktree local) | `438a994` | propre ; **non poussé, non fusionné** | **P0.1.6.1** et contrat V3 toiture (`construction_profiles_axis_v3_roof.json`, 48 profils) ; README `README_P0161.md`, `README_P016.md` |
| Branche `exp/construction-b2` (worktree local) | `ed79668` | propre | Kit pilote B.2 (intégration assets, non modifié) |
| Branche `feat/animation-mining-v01` (worktree local) | `d41c2e8` | **modifications et assets non suivis** (BVH, GLB, script de retarget, labs `mining_motion_lab`/`mining_anim_lab`) | Travaux RGB MoCap / Animation Factory P0.2, locaux |
| Branche `exp/human-rig-factory-v02` (worktree local) | `a8121a8` | **docs et labs non suivis** (`docs/human-rig-factory-v01/`, labs `human_rig_lab`, `playable_human_rig_lab`) | Human Rig Factory V0.1, mesures de fidélité, laboratoire de masque haut du corps |
| Branche `feat/environment-e01` (worktree local) | `f635481` | propre | E0.1/E0.2 (`ENVIRONMENT_ASSETS.md`, `ENVIRONMENT_E02.md`) |
| Branches `feat/world-lab` / `integration/worldlab-coop` (worktrees locaux) | `074b0b9`, `46a5fbb` | référence historique | World Lab, forêt, MultiMesh, coopération |
| `dev` (sources suivies) | `a8121a8` | propre pour les sources suivies | World Lab V0.2, `TREE_CONTRACT`, `HARVESTABLE_TREES`, `MOBILITY_REFINEMENT`, inventaire/craft/marchand |

Vérification des références et détection des obsolete : voir `MAINTENANCE.md`
et `tools/check_knowledge_bridge.py` (contrôle local sans dépendance).

Points d'entrée Ostravon utilisés pour la confrontation :

- `AGENTS.md` racine et `prototypes/fps-sandbox/AGENTS.md` (instructions projet,
  rappel coffre privé via `OSTRAVON_VAULT_PATH`).
- `docs/adr/0002-branch-workflow-and-protection.md`, `.github/workflows/ci.yml`
  (pas de push direct sur `dev`/`main`, CI Godot headless + `run_all.sh`).
- `prototypes/fps-sandbox/docs/` : `MOBILITY_REFINEMENT.md`, `INVENTORY_V2.md`,
  `PRIMITIVE_SURVIVAL.md`, `TREE_CONTRACT.md`, `HARVESTABLE_TREES.md`,
  `MERCHANT_V01.md`, `PVP_SPRINT.md`, `CHARACTER_PROFILE_P0.md`,
  `CHARACTER_ANATOMY_SOCKETS_FPV.md`, `CHARACTER_ASSETS.md`, `ROADMAP.md`,
  `MINING_*`, `PRIMITIVE_ASSET_CONTRACTS.md`, `ORIGINAL_MATERIAL_PIPELINE.md`.
- Labs et systèmes : `prototypes/fps-sandbox/labs/`, `player/`, `systems/`,
  `network/`, `ui/`, `tests/` (341 scénarios déclarés dans `tests/scenarios.txt`).

## 3. Vault Ostravon (privé — lecture seule, non recopié)

| Élément | Constat |
| --- | --- |
| Dépôt du Vault Ostravon (privé, hors dépôt public) | Consulté localement en lecture seule pendant l'audit. Aucune version, branche, référence interne, aucun chemin ni contenu privé n'est reproduit dans ce dépôt. |
| PR de migration #5 | Identifiée comme fusionnée ; aucun travail n'a été effectué dessus et elle n'a pas été modifiée. |
| État local | Entrées de travail préexistantes laissées intactes ; aucun fichier du Vault modifié. |
| Contenu | Décisions, RFC, contrats Ostravon, veilles, méthodes et plans internes : **non recopiés dans le dépôt public** (instruction de confidentialité du vault, 2026-12-14). Le Knowledge Bridge se limite à des références publiques ou à des synthèses techniques neutres. |
| Usage | Vérification de l'état, des limites et des statuts non adoptés ; aucune citation textuelle privée n'est reproduite. |

## 4. Travaux locaux et sauvegardes (hors dépôts)

Les emplacements ci-dessous sont **locaux à un poste** et ne sont pas
versionnés ; aucun chemin absolu ni nom de compte n'est stocké dans le bridge.

| Élément local (hors dépôt) | Constat |
| --- | --- |
| Dossiers locaux de recherche historique | Lots historiques (finals/rtv/sotf) présents sur le poste d'audit, non modifiés ; le bilan de migration 2026-12-17 indique qu'ils sont consolidés dans REA-Game (aucune recherche originale manquante). |
| Installation locale RGB MoCap | Application RGB MoCap 1.0.1 + runtime GEM-X présents, non modifiés par cette mission ; les faits mesurés sont dans `docs/human-rig-factory-v01/` (worktree local) et les notes de session privées. |
| Production Asset Factory locale | Productions (dont le kit pilote bois) et pipelines/licences présents, non modifiés. |
| Projet local P03 (essai prise à deux mains) | Existant, non modifié ; les résultats réutilisables sont résumés dans les fiches, sans copie d'assets. |
| Sauvegardes locales de migration et snapshots | Archives/bundles de migration et snapshots de travail présents, non modifiés ; aucun contenu de recherche nouveau. |

## 5. Outillage OpenCode

| Élément | Constat |
| --- | --- |
| Version installée | `opencode v2.6.6` (CLI + serveur API, constaté le 22/12/2026 ; qualification Qwen local réalisée sur cette version), processus desktop ouvert ; découverte skill/commande et routage vérifiés en session le 22/12/2026 |
| Configuration globale | `~/.config/opencode/opencode.json` non modifiée (dernière écriture antérieure à la mission) ; MCP existants `obsidian-ostravon`, `obsidian-main`, `browse` non modifiés |
| Instructions partagées | `ai-native-dev-stack/AGENTS.md` v2.5.0 lu, non modifié |
| Intégration retenue | Native, locale, versionnée : `AGENTS.md`, `.agents/skills/ostravon-knowledge/SKILL.md`, `.opencode/commands/knowledge.md`, documentation `docs/knowledge/`. Aucun agent par domaine, aucun serveur MCP supplémentaire, aucune base vectorielle. |
