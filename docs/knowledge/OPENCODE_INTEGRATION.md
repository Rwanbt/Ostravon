# Intégration native OpenCode

État : 2026-12-20 (Knowledge Bridge V0.2). OpenCode installé : **v2.6.6**
(`opencode-cli.exe --version`, constaté le 20/12/2026). La configuration
globale `~/.config/opencode/opencode.json` n'a pas été modifiée par le bridge ;
aucun serveur MCP, plugin, agent supplémentaire, ni dépendance payante ou base
vectorielle n'a été ajouté.

## 1. Mécanismes natifs retenus

Documentation de référence : OpenCode V2 — *Instructions*, *Skills*, *Commands*,
*Agents*, *References* (https://opencode.ai/docs/). Choix : fonctionnalités
locales, gratuites, versionnables dans le dépôt.

| Mécanisme | Fichier(s) ajouté(s)/modifié(s) | Comportement |
| --- | --- | --- |
| Instructions projet (`AGENTS.md`) | `AGENTS.md` (section en tête), `prototypes/fps-sandbox/AGENTS.md` (section avant « Développement du prototype ») | OpenCode charge les `AGENTS.md` ambiants ; les fichiers imbriqués sont découverts quand l'agent explore un dossier. La section Knowledge Bridge impose le routage en 9 étapes et le chargement à la demande. |
| Skill de routage | `.agents/skills/ostravon-knowledge/SKILL.md` | Découverte native via la source de compatibilité `.agents/skills` (OpenCode V2 recherche aussi `.opencode/skills`, projet natif prioritaire). Seuls l'ID, le nom et la description sont annoncés au modèle ; le corps n'est chargé qu'à l'appel de l'outil `skill` (ou via `@ostravon-knowledge`). Voir `OPENCODE_SKILLS.md`. |
| Commande personnalisée | `.opencode/commands/knowledge.md` | Commande projet `/knowledge <mission>` : son corps est soumis comme prompt, avec `$ARGUMENTS` remplacé par la mission. Aucun `agent`, `model`, `subagent` ou bloc shell `!` n'est fixé : elle respecte l'agent/modèle courant et n'exécute rien d'implicite. |
| Références documentaires | non créées par défaut ; voir §4 | Les `references` natives permettent d'exposer un dossier externe nommé (ex. checkout REA-Game local) sans le copier dans le dépôt. Non versionnées ici car dépendantes de la machine et de la confidentialité du dépôt REA-Game. |

### Ce qui n'a pas été fait (volontairement)

- **Aucun agent spécialisé par domaine** : la table de routage, une skill
  générique et une commande suffisent ; multiplier les agents créerait de la
  duplication et de la maintenance.
- **Aucun MCP supplémentaire, aucune base vectorielle, aucun plugin** : la
  recherche locale par fichiers et le routage documentaire natif couvrent le
  besoin ; les serveurs MCP existants (`obsidian-ostravon`, `obsidian-main`,
  `browse`) restent inchangés.
- **Aucune modification de la configuration globale** ni des skills existantes
  du stack (`ai-native-dev-stack`).
- **Pas de copie du corpus REA-Game** dans le dépôt Ostravon : le Knowledge
  Bridge pointe vers les sources (`REA-Game:…`).
- **Pas de miroir `.claude/skills/ostravon-knowledge`** : la skill est propre à
  OpenCode (source native `.agents/skills` déjà présente dans le dépôt) ; si une
  parité Claude Code est souhaitée plus tard, un miroir pourra être généré sans
  changer le contenu de la skill.

## 2. Comportement attendu à l'usage

- Mission construction/toiture → l'agent charge `docs/knowledge/INDEX.md`,
  `domains/construction.md`, `workflows/construction-development.md` puis, au
  besoin, `CONSTRUCTION`/`CAPABILITY_MATRIX`/`APPLICATION_MAP` ciblés et les
  sources REA-Game citées (Valheim/SOTF). Il ne charge ni les 22 dossiers
  binaires, ni les 92 références.
- Mission animation/piochage → `domains/animation.md` +
  `domains/character-rigging.md` + `domains/locomotion.md` +
  `workflows/animation-development.md` et les docs locales de lab.
- Mission déplacement/glissade → `domains/locomotion.md` +
  `domains/animation.md` + `domains/camera.md` + `workflows/movement-development.md`.
- Mission récolte → `domains/harvesting.md` + `domains/animation.md` +
  `domains/character-rigging.md` (+ `inventory.md`/`construction.md` selon
  l'action) et le workflow associé.
- Mission « ajouter un objet constructible » → `domains/construction.md` +
  `domains/inventory.md` + `workflows/construction-development.md`.
- Mission V0.2 (forêt crédible, arbre récoltable, matériau forestier,
  optimisation d'une parcelle, animation de minage, machine industrielle) →
  `ROUTING_MATRIX.md` (ligne utile) + fiches domaine + workflow + registres
  ciblés (`TECHNOLOGY_REGISTRY.md`, `TOOL_SELECTION.md`,
  `PROVENANCE_REGISTRY.md`) ; ne charger les registres que par section utile.

Le détail des documents sélectionnés et des volumes de contexte simulés est
dans `VALIDATION.md` (V0.1) et `VALIDATION_V02.md` (V0.2, cinq exercices).
OpenCode recharge automatiquement skills/commandes et
config en cas de changement (un `/reload` force un rechargement complet si
nécessaire) ; aucun redémarrage n'est requis.

## 3. Vérification de la découverte native

- Emplacement de la skill : `.agents/skills/ostravon-knowledge/SKILL.md` (ID
  dérivé du dossier : `ostravon-knowledge`, casse exacte). La description
  contient les déclencheurs de domaines pour que le modèle l'annonce.
  OpenCode V2 recherche `.opencode/skills/`, `.claude/skills/` et
  `.agents/skills/` (projet) ; `.opencode/skills/` étant prioritaire, un
  déplacement futur de la skill vers `.opencode/skills/ostravon-knowledge/`
  est possible sans changer son ID, mais n'est pas requis pour V0.2.
- Inventaire et décisions de compétences : `OPENCODE_SKILLS.md` (aucune
  nouvelle skill créée, aucune collection externe installée).
- Emplacement de la commande : `.opencode/commands/knowledge.md` (nom `/knowledge`).
  Le corps ne contient ni `tool`/shell ni surcharge de modèle.
- Les instructions sont aussi présentes dans `AGENTS.md` racine et
  `prototypes/fps-sandbox/AGENTS.md`, donc le routage fonctionne même sans
  charger la skill.
- Test de fumée conseillé dans une session OpenCode : ouvrir le dépôt à la
  racine, demander « aide-moi à corriger un snapping de toiture » et vérifier
  que l'agent lit `INDEX.md`, `domains/construction.md`,
  `workflows/construction-development.md` (et non tout `REA-Game`). La
  simulation documentaire correspondante est dans `VALIDATION.md`.

## 4. Référence locale optionnelle vers REA-Game (non versionnée)

Si un checkout local de REA-Game existe (ex. `../REA-Game` ou chemin
personnel), un utilisateur peut l'exposer comme référence nommée dans sa
configuration **locale** `opencode.jsonc` (ne pas versionner de chemin
personnel ni de secret dans le dépôt public) :

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "references": {
    "rea-game": {
      "path": "../REA-Game",
      "description": "Source de vérité technique REA-Game ; lire uniquement les chemins cités par docs/knowledge/."
    }
  }
}
```

Les références ne donnent aucun droit d'écriture supplémentaire et ne sont pas
attachées automatiquement par le texte : l'agent doit lire le chemin demandé.
Le Knowledge Bridge fonctionne sans cette configuration, en lisant les sources
depuis le checkout ou la copie locale de REA-Game.

### MCP — forme V2 attendue (aucun serveur ajouté)

La configuration V2 attend `mcp.servers.<nom>` avec `type: "local"`, `command`
et `disabled: true` pour garder une entrée inactive ; `enabled` n'est pas un
champ V2. Certains README tiers (dont MCP for Blender) montrent encore
l'ancienne forme `mcp.<nom>`. Aucun serveur MCP n'est nécessaire au Knowledge
Bridge V0.2 : ne pas en ajouter sans besoin explicite, revue de sécurité et
accord humain ; toute entrée éventuelle doit rester `disabled: true`, sur
localhost, avec télémétrie coupée.

## 5. Confidentialité et maintenance

- Le Knowledge Bridge ne contient que des synthèses publiques ou neutres ; il ne
  copie pas le Vault privé. Les instructions existantes de résolution du coffre
  (`OSTRAVON_VAULT_PATH`) restent inchangées dans `prototypes/fps-sandbox/AGENTS.md`.
- Mettre à jour `SOURCE_REGISTRY.md` quand le commit de référence REA-Game ou
  l'état des worktrees change ; mettre à jour une fiche domaine uniquement
  lorsqu'un fait validé change.
- Ajouter un fait nouveau dans la fiche du domaine, pas dans dix fichiers ; ne
  pas dupliquer le corpus REA-Game.
- La procédure de mise à jour et la détection des références obsolètes sont
  décrites dans `MAINTENANCE.md` ; le contrôle local est
  `python tools/check_knowledge_bridge.py --rea-root <chemin REA-Game>` (option
  `--strict` en revue finale). Il vérifie liens internes, chemins REA-Game,
  commit de référence, fichiers d'intégration requis et absence de chemins
  machine dans le bridge.
