# Blender MCP durable — OST-TECH-04

Installation locale et reproductible de `mcp-for-blender==2.6.7` (PyPI, GPL-3.0-or-later) pour Blender 5.3.0, hors `%TEMP%`, sans toucher au profil Blender personnel ni à la configuration OpenCode globale.

## Emplacement par défaut

`C:\Users\scott\Documents\Projet par défaut\Ost-Tech-04\blender-mcp\`

| Sous-dossier | Contenu |
| --- | --- |
| `venv\` | Python 3.12.10 + dépendances gelées par `requirements.lock` (31 paquets, `mcp-for-blender` 2.6.7, `mcp` 1.30.0, `httpx` 0.29.0) |
| `blender\scripts\addons\addon.py` | Addon 2.9 copié depuis `blender_mcp\bundled\addon.py` de la wheel (SHA-256 `D3AF9B040E480123739E98208411FE4E1F172A8B567F409FBB3B017F002616AD`) |
| `blender\config\userpref.blend` | Profil isolé avec l'addon activé |
| `blender.pid` | PID du Blender isolé lancé par `start.ps1` |
| `requirements.lock` | Gel exact des dépendances qualifiées |

## Installation / réparation

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

Paramètres optionnels : `-InstallDir`, `-PythonExe`, `-UvExe`, `-BlenderExe`. Le script crée le venv avec `uv`, installe `requirements.lock`, copie l'addon depuis la wheel et l'active dans le profil isolé (`enable_addon.py`). Prérequis : `uv` 0.12.15, Python 3.12.10, Blender 5.3.0.

## Démarrage

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\start.ps1
# ou avec une scène :
powershell -NoProfile -ExecutionPolicy Bypass -File .\start.ps1 -Scene "C:\...\fichier.blend"
```

Variables positionnées pour le processus Blender : `BLENDER_USER_CONFIG` et `BLENDER_USER_SCRIPTS` dans le dossier durable, `DISABLE_TELEMETRY=true`, `BLENDER_MCP_DISABLE_TELEMETRY=true`, `MCP_DISABLE_TELEMETRY=true`, `BLENDERMCP_NO_UPDATE_CHECK=1`, `BLENDER_MCP_SAFE_MODE=1`. Le serveur écoute uniquement sur `127.0.0.1:9876`. Le script attend l'ouverture du port (30 s max).

Configuration OpenCode projet (`C:\Users\scott\Documents\Projet par défaut\opencode.json`) :

```json
{
  "mcp": {
    "servers": {
      "blender": {
        "type": "local",
        "command": ["C:/Users/scott/Documents/Projet par défaut/Ost-Tech-04/blender-mcp/venv/Scripts/python.exe", "-m", "blender_mcp"],
        "environment": {
          "DISABLE_TELEMETRY": "true", "BLENDER_MCP_DISABLE_TELEMETRY": "true", "MCP_DISABLE_TELEMETRY": "true",
          "BLENDERMCP_NO_UPDATE_CHECK": "1", "BLENDER_MCP_SAFE_MODE": "1",
          "BLENDER_HOST": "localhost", "BLENDER_PORT": "9876"
        }
      }
    }
  }
}
```

Vérification directe dans OpenCode : `tools.blender.get_addon_status` → `blender_version: "5.3.0"`, `addon_version: [2, 9]`, `protocol_version: 22`, `telemetry_consent: false`, `premium_generators: []`, bibliothèques/générateurs/médias/rendu `off`. `tools.blender.look` donne une image réelle de la scène.

## Arrêt

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\stop.ps1
```

Arrête uniquement le PID de `blender.pid` (refuse tout autre processus) et vérifie la fermeture du port 9876.

## Désinstallation

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1           # simulation (dry run)
powershell -NoProfile -ExecutionPolicy Bypass -File .\uninstall.ps1 -Force    # supprime le dossier durable
```

Le script refuse les chemins protégés et vérifie la signature du dossier. Ensuite, retirer manuellement l'entrée `blender` de `mcp.servers` dans `opencode.json` (ou restaurer `Ost-Tech-04\backups\opencode.json.before-ost-tech-04`) et redémarrer OpenCode. Le profil Blender personnel et `%TEMP%\ost-tech-02` ne sont pas concernés.

## Limites

- Outil facultatif d'inspection/look-dev ; toute correction retenue doit être reportée dans le script headless versionné.
- Socket local sans authentification ; safe mode = validateur d'entrée, pas un sandbox.
- Aucun générateur payant, marketplace ou rendu cloud activé ; aucune clé API.
- `opencode mcp list` n'est pas nécessaire ; la preuve de communication directe est l'appel des outils `tools.blender.*` depuis une session OpenCode.
