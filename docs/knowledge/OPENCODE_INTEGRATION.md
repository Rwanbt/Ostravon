# Intégration native OpenCode

État : 2026-12-22 (Knowledge Bridge V0.2 + exploitation Qwen local). OpenCode installé : **v2.6.6**
(`opencode-cli.exe --version`, constaté le 20/12/2026, revérifié le 22/12/2026). La configuration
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

### 2.1 Point d'entrée KB pour une mission code

Le Knowledge Bridge V0.2 est porté par la branche d'intégration (`dev`) et peut
être lu depuis un worktree KB V0.2 existant, sans changer la branche du
worktree de développement ni recopier `docs/knowledge/` dans chaque worktree.

1. Identifier la branche et le commit du worktree de développement courant.
2. Lire `INDEX.md`, puis seulement la ligne utile de `ROUTING_MATRIX.md`, et les
   fiches/workflows ciblés depuis le worktree KB V0.2 de référence.
3. Vérifier les sources citées et l'implémentation réelle du worktree de
   développement ; ne pas confondre l'état du KB avec celui de la branche en
   cours.
4. Ne pas créer de copie du KB par worktree ; ce point d'entrée est temporaire
   et doit rester portable (aucun chemin machine absolu dans le bridge).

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

## 6. Qwen local à la demande (qualification 2026-12-22)

**Arbitrages Scott du 22/12/2026 (non ratifiés par Erwan à cette date)** :
OpenCode Go reste le modèle principal ; Qwen local est utilisé à la demande,
sans démarrage automatique. L'agent natif `explore` est réutilisé ; aucun agent
Knowledge n'est créé et la création d'un Reviewer dédié est reportée. La
configuration globale OpenCode n'est pas modifiée ; aucune mesure comparative
des économies réelles de tokens cloud n'a été établie.

### 6.1 Démarrage et arrêt manuels

Depuis le dossier d'installation locale de Qwen (non versionné, chemins non
stockés dans le bridge), lancer le script existant sans modifier ses
paramètres :

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\start-qwen.ps1
```

Vérifier ensuite `http://127.0.0.1:8082/v1/models` (modèle `qwen4-35b-a3b`,
contexte configuré 131072) et sélectionner `local-qwen4/qwen4-35b-a3b`.

Arrêt : `Ctrl+C` dans la fenêtre du script. Depuis une autre fenêtre, identifier
le PID du processus `llama-server` lancé et arrêter uniquement celui-ci avec
`Stop-Process -Id <PID>` ; ne pas utiliser `Stop-Process -Name llama-server`,
qui arrêterait tous les serveurs `llama.cpp` de la machine.

### 6.2 Usages qualifiés et limites

| Usage | Statut | Recours |
| --- | --- | --- |
| Exploration du code en lecture seule | **Validé** | Qwen local pour une recherche ciblée et bornée |
| Recherche documentaire Knowledge Bridge | **Validé** | Qwen local sur un périmètre de fiches/workflows borné |
| Synthèse technique et brouillon documentaire | **Utilisable sous conditions** | Réponse courte, relecture humaine |
| Revue de code | **Utilisable sous conditions** | Petit diff fourni, prompt strict, limite de temps, vérification humaine |
| Modification ciblée sur fixture de test | **Validé** | Fichier isolé + test, diff vérifié ; aucune validation sur une fonctionnalité Godot complexe |
| Développement complexe / architecture | **Non testé** | Réserver à OpenCode Go |

- **Matériel** : le profil qualifié a consommé environ 7,7 à 8,6 Gio de VRAM en
  plus de la base observée du bureau et des autres applications (~1,8 Gio),
  soit une consommation GPU totale observée d'environ 9,5 à 10,4 Gio sur une
  carte de 12 Gio ; mémoire hôte du serveur `llama-server` ~18 à 20 Gio. Ne pas
  lancer Qwen en parallèle de ComfyUI ou d'un rendu Blender lourd ; un seul
  moteur lourd à la fois.
- **Contexte** : la fenêtre configurée est de 131 072 tokens et le serveur
  démarre avec `-c 131072` (`n_ctx=131072`) ; la campagne du 22/12 n'a sollicité
  que des contextes réels d'environ 9 000 à 20 000 tokens. L'usage effectif de
  la fenêtre complète de 131k n'est pas requalifié par cette campagne ; les
  mesures historiques du 06/12 restent la référence.
- **Performance et dérive** : sur les contextes réels testés, le prefill observé
  est d'environ 140 à 220 tok/s et la génération de 30 à 45 tok/s avec des
  chutes ponctuelles ; un premier tour peut dépasser une minute. Un essai de
  revue non borné a dépassé 540 s et a continué en arrière-plan après arrêt du
  client : borner la mission, limiter les outils et la longueur de réponse,
  surveiller et arrêter le serveur ou la session en cas de dérive.
- **Repli** : si le serveur est arrêté, saturé ou hors périmètre, utiliser
  OpenCode Go (ou le modèle parent) ; ne pas adresser une délégation à
  `local-qwen4` lorsqu'il est indisponible.

### 6.3 Délégation ponctuelle à `explore` avec Qwen local

Depuis une session principale OpenCode Go, appeler l'outil natif `subagent`
avec `agent = explore` et `model = local-qwen4/qwen4-35b-a3b`, pour une mission
de lecture seule bornée. Aucune configuration supplémentaire n'est nécessaire
pour cette délégation ponctuelle : le modèle effectivement utilisé est celui de
la session enfant. Une affectation par défaut de l'agent `explore` à Qwen
nécessiterait une modification de configuration d'agent, non appliquée.

La session principale conserve son propre coût d'orchestration en tokens cloud
lorsqu'elle délègue ; l'exécution du sous-agent local n'appelle pas de modèle
cloud. Aucune économie chiffrée de quota ou de tokens ne doit être annoncée
avant mesure dédiée.
