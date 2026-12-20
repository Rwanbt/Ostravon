# Installations, configurations et désinstallation — OST-TECH-02

**Date :** 20 décembre 2026 (complété le 21 décembre pour le test direct OpenCode ↔ Blender MCP — voir `mcp-direct/report.md`, qui recrée un espace temporaire et laisse Blender ouvert). Aucune installation globale n'a été effectuée : ni Python système, ni Blender global, ni Godot, ni ComfyUI, ni configuration OpenCode globale.

## 1. Inventaire des installations et configurations

| Élément | Emplacement | Contenu / version | Portée |
| --- | --- | --- | --- |
| Worktree Git isolé | `Jeux vidéo/_worktrees/ost-tech-02` | Branche locale `exp/ost-tech-02-blender-qualification`, base `ed79668` (`exp/construction-b2`) | Aucun commit, push, merge ou modification de `dev`, `main`, du serveur DEV, du lab forestier ou des autres worktrees. |
| Venv MCP temporaire | `%TEMP%\ost-tech-02\venv` | Python 3.12.10 ; `mcp-for-blender==2.6.7` (PyPI), `mcp==1.30.0`, `httpx==0.29.0`, 31 paquets (`logs/mcp_venv_freeze.txt`) | Temporaire, supprimé en fin de mission. |
| Venv de comparaison PyPI | `%TEMP%\ost-tech-02\venv_pypi` | `mcp-for-blender==2.6.7` | Temporaire, pour vérifier `config.py` dans la wheel ; supprimé. |
| Clones de lecture | `%TEMP%\ost-tech-02\external\` | `mcp-for-blender` `4cae3ff`, `el4cteo-blender-skills` `164b01d`, `arjun988-blender-skills` `7b6c2b1` | Hors dépôt, non versionnés, supprimés. |
| Profil Blender isolé | `%TEMP%\ost-tech-02\blender\config` et `...\scripts\addons` | `addon.py` (addon 2.9) copié et activé dans `userpref.blend` isolé | N'affecte pas `%APPDATA%\Blender Foundation\Blender\5.3`. |
| Processus Blender de qualification | PID 34140, Blender 5.3.0 GUI | Session `ostravon-ostech02-bridge-bay-b-v1.blend` (variante B), socket `127.0.0.1:9876`, safe mode, télémétrie coupée | Arrêté en fin de qualification. |
| Configuration OpenCode de test | `%TEMP%\ost-tech-02\opencode-test\opencode.jsonc` | Entrée `mcp.servers.blender-qualification` créée par `opencode mcp add` (non globale) | Supprimée avec le dossier temporaire ; `~/.config/opencode/opencode.json` inchangé. |
| Skills EL4CTEO sélectionnées | `<worktree>/.opencode/skills/` | 6 skills, 44 fichiers, 338 682 octets (`blender-core`, `blender-pbr-materials`, `blender-retopology-uv`, `blender-game-optimization`, `blender-asset-qa`, `blender-export-pipelines`) | Worktree uniquement, non commitées, aucune installation globale. |
| Projet Godot de validation isolé | `<worktree>/tools/blender_qualification/ost_tech_02/godot_validation/` | `project.godot` Forward+ 4.7.2, scène, script, test, 3 GLB et spec copiés ; cache `.godot/` et textures extraites générés localement | Aucun changement du lab forestier ni du serveur DEV. |
| Godot 4.7.2 | `C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe` | Version préinstallée, non modifiée | Utilisée pour import, test headless et captures. |
| Blender 5.3.0 | `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe` | Version préinstallée, non modifiée | Utilisée pour A, B et rendus. |
| Cache Godot du worktree FPS Sandbox | `<worktree>/prototypes/fps-sandbox/.godot/` | Généré par une tentative d'import headless ; ignoré par Git | Sans effet sur le projet FPS Sandbox principal ; fichiers lab ajoutés puis retirés. |
| Processus Godot de recette | Lancé en fin de mission depuis le projet Godot isolé | Scène `construction_compare_ost_tech_02.tscn`, 1280 × 720 ; fenêtre PID 10368, console PID 8804 | Laissé ouvert pour la recette humaine ; `Échap` pour quitter. |

### Variables d'environnement utilisées pour MCP et Blender

```text
DISABLE_TELEMETRY=true
BLENDER_MCP_DISABLE_TELEMETRY=true
MCP_DISABLE_TELEMETRY=true
BLENDERMCP_NO_UPDATE_CHECK=1
BLENDER_MCP_SAFE_MODE=1
BLENDER_HOST=localhost
BLENDER_PORT=9876
```

### Nettoyage déjà effectué

- Blender de qualification arrêté ; socket `127.0.0.1:9876` fermé ; les clones, venvs, profil Blender isolé et configuration OpenCode de test sous `%TEMP%\ost-tech-02` ont été supprimés après export des journaux et du gel des dépendances.
- Les sauvegardes Blender `.blend1` générées dans le worktree ont été supprimées.
- La modification accidentelle de `default_bus_layout.tres` par l'import Godot du worktree FPS Sandbox a été restaurée depuis Git ; les fichiers de lab temporaires ajoutés dans `prototypes/fps-sandbox/labs/construction_lab/` ont été retirés (la scène canonique vit dans le projet Godot isolé).

## 2. Procédure de désinstallation / désactivation

### 2.1 Blender MCP (installation temporaire déjà nettoyée)

Si l'installation temporaire devait être recréée puis retirée :

```powershell
# 1. Fermer Blender de qualification (fenêtre ou PID du processus lancé avec le profil isolé)
Stop-Process -Id <PID_BLENDER_ISOLE> -ErrorAction SilentlyContinue
# 2. Supprimer l'espace temporaire complet (venvs, clones, profil Blender isolé, config OpenCode de test)
Remove-Item -LiteralPath "$env:TEMP\ost-tech-02" -Recurse -Force
# 3. Nettoyer le cache uv des paquets MCP si une installation globale a été faite ailleurs
uv cache clean mcp-for-blender
```

Si Blender MCP avait été installé globalement sur un autre poste : désactiver/supprimer l'addon **MCP for Blender** dans `Edit > Preferences > Add-ons`, supprimer l'entrée `blender` du client MCP, puis supprimer le paquet `mcp-for-blender` de l'environnement concerné. Ici, aucune de ces actions globales n'est nécessaire.

### 2.2 Skills EL4CTEO (worktree uniquement)

```powershell
$clone = '<clone EL4CTEO>'
$wt = 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\_worktrees\ost-tech-02'
node "$clone\cli\blender-skills.js" uninstall --agent opencode --project $wt `
  --skills blender-core,blender-pbr-materials,blender-retopology-uv,blender-game-optimization,blender-asset-qa,blender-export-pipelines
# ou, plus simplement, supprimer le dossier copié :
Remove-Item -LiteralPath "$wt\.opencode\skills" -Recurse -Force
```

Aucune skill n'a été installée dans `~/.config/opencode/skills`, `~/.claude/skills` ou `~/.agents/skills`.

### 2.3 Worktree et livrables de qualification

Après recette humaine et décision de Scott, si le worktree doit être supprimé :

```powershell
git -C 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon' worktree remove --force `
  'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\_worktrees\ost-tech-02'
git -C 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon' branch -D exp/ost-tech-02-blender-qualification
```

Attention : `--force` supprime aussi les livrables non commités du worktree. Ne l'exécuter qu'après décision explicite ; en attendant, les livrables restent dans le worktree.

### 2.4 Projet Godot de validation

La scène de recette se ferme avec `Échap` ou la croix de la fenêtre. Le projet Godot isolé peut être supprimé avec le worktree ; sinon, son cache `.godot/` est régénérable par `Godot --headless --path <godot_validation> --import`. Aucun service, tâche planifiée ou processus persistant n'a été créé.
