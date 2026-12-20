# Compétences OpenCode — inventaire et décisions V0.2

État : 2026-12-20. Audit du mécanisme réellement installé (**OpenCode v2.6.6**
sur le poste d'audit) et des compétences présentes. Aucune collection externe
n'a été installée ; aucune nouvelle compétence n'est créée par cette fiche.

## 1. Mécanisme vérifié (OpenCode V2)

- **Découverte** (documentation V2 `https://opencode.ai/docs/skills/`) :
  - projet natif : `.opencode/skills/` ;
  - compatibilité projet : `.claude/skills/`, `.agents/skills/` ;
  - global : `~/.config/opencode/skills/`, compatibilité `~/.claude/skills/`,
    `~/.agents/skills/` ;
  - sources supplémentaires via le champ `skills` de `opencode.json(c)`.
- **Chargement** : à chaque étape, seuls l'ID, le nom et la description des
  compétences autorisées sont annoncés au modèle ; le corps Markdown n'est
  chargé qu'à l'appel de l'outil `skill` (ou via `@skill-id`). Les fichiers de
  soutien ne sont pas chargés automatiquement.
- **Précédence** : `.opencode/skills/` projet est prioritaire sur
  `~/.config/opencode/skills` et sur les sources de compatibilité `.claude` /
  `.agents`. L'ID vient du nom de dossier (kebab-case, sensible à la casse).
- **Surcharge de contexte** : `metadata.opencode/autoinvoke: false` (ou
  `disable-model-invocation: true`) retire la compétence de la liste annoncée
  tout en permettant son chargement explicite par ID.
- **MCP** : la configuration V2 attend `mcp.servers.<nom>` avec `type: local`,
  `command`, `disabled` (et non `enabled`). Aucun serveur MCP n'a été ajouté.
- **État local constaté** : la compétence projet `ostravon-knowledge` est dans
  `.agents/skills/ostravon-knowledge/SKILL.md` (source de compatibilité,
  découverte) ; la commande `/knowledge` est dans `.opencode/commands/knowledge.md`.
  Déplacer la compétence vers `.opencode/skills/` est une amélioration de
  priorité native V2, non une obligation immédiate.

## 2. Inventaire des compétences présentes

### 2.1 Compétences du dépôt Ostravon (`.agents/skills/`)

| Compétence | Rôle | Lien avec le Knowledge Bridge |
| --- | --- | --- |
| `ostravon-knowledge` | Routage et chargement contextuel des connaissances Ostravon / REA-Game | **Compétence de routage principale** ; charge `INDEX.md`, la matrice et les fiches utiles |
| `ai-pilot` | Rendre une application pilotable par un agent via JSON-RPC sémantique | Hors KB ; outillage agent |
| `commit-convention` | Format des commits conventionnels | Hors KB ; workflow Git |
| `github-triage` | Tri des idées/bugs/constats vers le backlog | Hors KB ; gouvernance |
| `implementation-economy` | Économie d'implémentation après cadrage | Hors KB ; code |
| `issue-to-implementation` | Workflow Issue → PR fusionnée | Hors KB ; gouvernance |
| `stack-upgrade` | Mise à jour du stack | Hors KB ; méta-outil |
| `verify-ai-docs` | Santé de la documentation IA | Hors KB ; méta-outil |
| `verify-standards` | Gouvernance qualité | Hors KB ; méta-outil |

### 2.2 Compétences globales / de compatibilité (non copiées)

Les répertoires `~/.agents/skills` et `~/.claude/skills` contiennent les
compétences du stack (`critic`, `debt-*`, `mvp-debt-report`,
`reverse-engineer-anything`, etc.) et les mêmes compétences de gouvernance.
Elles restent globales, hors dépôt, et ne sont pas dupliquées dans Ostravon.
`~/.config/opencode/skills` est absent sur le poste audité.

## 3. Compétences candidates et décisions

| Besoin | Procédure existante qui couvre déjà | Décision V0.2 |
| --- | --- | --- |
| Modélisation Blender, export GLB | `workflows/asset-development.md` + `TOOL_SELECTION.md` §4.1 + `TECHNOLOGY_REGISTRY.md` | **Pas de nouvelle compétence.** Candidate `blender-asset-production` seulement après deux assets pilotes réussis avec la même procédure |
| Matériaux PBR, UV, répétition | `workflows/asset-development.md` + `TOOL_SELECTION.md` §4.1/4.3 + travaux matériaux existants | **Pas de nouvelle compétence** avant le pilote Material Maker |
| Retopologie, LOD, collisions | `domains/environment.md`, `domains/construction.md`, `domains/performance.md` + `TOOL_SELECTION.md` §4.1/4.5 | **Pas de nouvelle compétence.** Candidate `godot-asset-import-validation` seulement si le besoin de contrôles headless se répète sur plusieurs assets |
| Import Godot / validation d'asset | `workflows/asset-development.md` + scripts/outils existants (`verify_asset.py`, `verify_godot.gd` locaux) | **Pas de nouvelle compétence** ; réutiliser les scripts existants et le workflow |
| Rigging, skinning, retargeting | `domains/character-rigging.md`, `domains/animation.md`, `workflows/character-development.md` | **Pas de nouvelle compétence** avant diagnostic RGB MoCap et stabilisation du squelette canonique |
| Végétation, terrain, eau | `domains/environment.md`, `domains/performance.md`, `TOOL_SELECTION.md` §4.5, `ROUTING_MATRIX.md` | **Pas de nouvelle compétence** ; l'eau n'est pas assez mature pour une procédure stable |
| Physique, navigation | `domains/harvesting.md`, `domains/locomotion.md`, `domains/networking.md`, `TOOL_SELECTION.md` | **Pas de nouvelle compétence** ; la navigation n'a aucun usage gameplay dans le code lu |
| Profilage des performances | `domains/performance.md` + expérimentations existantes + `TOOL_SELECTION.md` | **Pas de nouvelle compétence** ; réutiliser les instruments et protocoles documentés |
| Vérification des licences | `PROVENANCE_REGISTRY.md`, `TOOL_SELECTION.md` §3, `TECHNOLOGY_REGISTRY.md` | **Pas de nouvelle compétence** avant validation d'une procédure juridique humaine ; candidate `license-provenance-check` à réévaluer après revue humaine |
| Effets visuels | `TOOL_SELECTION.md`, `ROUTING_MATRIX.md`, `domains/performance.md` | **Pas de nouvelle compétence** ; aucune REA VFX dédiée |
| Production industrielle | `ROUTING_MATRIX.md`, `domains/construction.md`, `domains/inventory.md` | **Pas de nouvelle compétence** ; domaine encore au stade de routage |

## 4. Règles pour éviter la surcharge de contexte

- Une seule compétence de routage KB (`ostravon-knowledge`) ; ne pas créer une
  compétence par domaine ni par factory.
- Les descriptions doivent rester courtes et contenir les déclencheurs ; le
  corps de la compétence renvoie à `INDEX.md`, `ROUTING_MATRIX.md` et aux fiches
  utiles au lieu de recopier le corpus.
- Ne pas installer de collections externes (Blender, animation, etc.) sans
  revue de contenu, de licence et de sécurité ; les compétences tierces ne sont
  pas des dépendances du pipeline.
- Ne pas ajouter de MCP pour « exposer » le Knowledge Bridge : les fichiers
  locaux, `AGENTS.md`, la compétence et la commande suffisent.
- Si une compétence est créée plus tard : l'écrire dans
  `.opencode/skills/<id>/SKILL.md`, ID kebab-case identique au dossier, et
  envisager `metadata.opencode/autoinvoke: false` pour les compétences
  spécialisées chargées explicitement.
