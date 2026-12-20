# Rapport Knowledge Bridge V0.2 — consolidation

Date : 2026-12-20. Statut : **livrable documentaire local, non fusionné**.
Aucune modification du runtime, des scènes, des assets, des tests, de
ComfyUI, de Python ou de Godot. Aucune installation. Aucun contenu privé du
Vault recopié.

## 1. Objet

Capitaliser les résultats de GRB-002 et OST-TECH-01 et transformer le
Knowledge Bridge V0.1 en outil de préparation de missions : routage par
factory/domaine, registre des technologies et licences, procédure de sélection
d'outils, inventaire des compétences OpenCode, backlog consolidé et cinq
exercices documentaires mesurés.

## 2. Sources de vérité utilisées

- REA-Game `origin/main` `4aa0f48` (2026-12-20) :
  - `REA-Game:research/reference-games/ghost-recon-breakpoint/analysis/grb-002/00-executive-summary.md`
    et rapports associés (PR #36 fusionnée) ;
  - `REA-Game:research/tooling/technology-ecosystem-2026/README.md`
    (26 entrées, PR #37 fusionnée en squash).
- Dépôt Ostravon `origin/dev` `98f21ee` (Knowledge Bridge V0.1 fusionné) et
  fichiers de travail du worktree `docs/knowledge-bridge-v02`.
- OpenCode v2.6.6 local et documentation V2 (skills, MCP, références).

## 3. Fichiers ajoutés

- `docs/knowledge/ROUTING_MATRIX.md` — matrice de routage par domaine/factory
  (14 domaines) et missions d'exemple.
- `docs/knowledge/TECHNOLOGY_REGISTRY.md` — registre opérationnel des
  technologies, bibliothèques natives et outils (26 entrées REA synthétisées).
- `docs/knowledge/TOOL_SELECTION.md` — entonnoir de sélection, porte
  licence/provenance/sécurité, workflows et contrats de sortie.
- `docs/knowledge/PROVENANCE_REGISTRY.md` + `provenance-registry.json` —
  registre initial de provenance et licences (outils, poids, assets).
- `docs/knowledge/OPENCODE_SKILLS.md` — inventaire des compétences et décisions
  de création.
- `docs/knowledge/VALIDATION_V02.md` — cinq exercices documentaires et volumes.
- `docs/knowledge/REPORT_V02.md` — ce rapport.

## 4. Fichiers modifiés

- `docs/knowledge/INDEX.md` — pointeur vers la matrice, routage étendu V0.2,
  carte du dossier complétée, procédure permanente actualisée.
- `docs/knowledge/SOURCE_REGISTRY.md` — commit REA-Game `4aa0f48`, PR #36/#37,
  volumes mis à jour (1 505 fichiers, 1 412 texte/données, 33 884 005 octets),
  renvois outillage et GRB-002.
- `docs/knowledge/OPENCODE_INTEGRATION.md` — OpenCode v2.6.6, découverte
  `.opencode/skills` prioritaire et `.agents/skills` compatible, forme MCP V2
  `mcp.servers` avec `disabled`, renvoi aux documents V0.2.
- `docs/knowledge/BACKLOG.md` — candidats KB-16 à KB-21 et note de priorité
  immédiate (chantier forestier en cours, recette humaine, performances,
  sécurisation).
- `docs/knowledge/GAPS.md` — manques constatés par la consolidation V0.2.
- `docs/knowledge/MAINTENANCE.md` — fichiers requis V0.2, contrôle du registre
  de provenance, journal de maintenance.
- `tools/check_knowledge_bridge.py` — documents V0.2 requis et validation du
  registre de provenance (JSON, champs, identifiants uniques, statuts).
- `.agents/skills/ostravon-knowledge/SKILL.md` et `.opencode/commands/knowledge.md`
  — renvoi à `ROUTING_MATRIX.md` et aux registres ciblés sans alourdir le
  contexte.

## 5. Décisions de conception

- **Réutiliser l'architecture V0.1** : un seul dossier `docs/knowledge/`, un
  seul point d'entrée `INDEX.md`, une seule compétence de routage, une seule
  commande `/knowledge`. Aucune base vectorielle, aucun MCP, aucun agent par
  domaine, aucune collection externe de skills.
- **Ne pas dupliquer REA-Game** : les registres renvoient aux dossiers
  `REA-Game:…` par chemins logiques ; les fiches domaine existantes restent la
  synthèse de contexte.
- **Routes par factory** dans une matrice unique au lieu de créer sept fiches
  concurrentes ; les fiches dédiées ne seront créées que sur besoin répété.
- **Licences** : registre initial avec statuts explicites ; pas de conclusion
  automatique d'interdiction des assets générés ; revue humaine pour DINOv3,
  Pixal3D, MoGe-2, RGB MoCap et redistribution des poids.
- **Compétences** : aucune nouvelle skill créée ; `ostravon-knowledge` suffit ;
  candidates `blender-asset-production` et `godot-asset-import-validation`
  réservées à un besoin répété après pilote.
- **Contexte** : ne jamais injecter toute la matrice ou tous les registres dans
  le prompt ; charger la ligne utile, les fiches, le workflow et les sections
  de registre nécessaires.

## 6. Validation

- `python tools/check_knowledge_bridge.py --rea-root <checkout REA-Game propre> --strict`
  exécuté sur le worktree V0.2 : résultat reporté dans le rapport de mission
  local ; le contrôle vérifie liens, chemins REA, commit de référence, fichiers
  requis V0.2 et registre de provenance.
- Cinq exercices documentaires mesurés : 13 à 19 documents et 160–342 ko
  (~40–86 k tokens estimés en borne haute, 0,47–1,01 % du corpus REA), sans
  chargement de `INVENTORY.md`, `CAPABILITY_MATRIX.md`, `APPLICATION_MAP.md`
  ni `GAPS.md` par défaut.
- Aucun test runtime, aucune mesure de performance, aucune modification de
  code de jeu.

## 7. Limites et suite

- Validation **documentaire** uniquement ; les résultats de tests Godot ne
  sont pas relancés ici.
- Fiches factory dédiées non créées ; l'eau, les VFX et l'industrie restent
  des domaines routés mais peu documentés.
- Travaux forestiers, construction et animation locaux non fusionnés dans
  `origin/dev` : à vérifier dans leurs worktrees avant toute réutilisation.
- Licences ouvertes : DINOv3, Pixal3D, MoGe-2, RGB MoCap ; aucune décision
  juridique n'est prise par ce bridge.
- Prochaine étape : revue humaine de la PR documentaire, puis premiers essais
  ciblés uniquement après clôture du chantier forestier en cours et validation
  de Scott/Erwan.
