# Reproductibilité — OST-TECH-02

Ce dossier contient les scripts et paramètres nécessaires pour reconstruire, rejouer, valider et comparer les variantes A et B de la passerelle forestière modulaire.

## 1. Arborescence

```text
tools/blender_qualification/ost_tech_02/
├── bridge_core.py                  # bibliothèque Blender commune (géométrie, matériaux, ancres, export, présentation)
├── spec/bridge_bay_spec.json       # copie de travail de la spec (la copie Godot est dans godot_validation/assets/...)
├── materials/prepare_iron_textures.py
├── method_a/build_variant_a.py     # méthode A : Blender headless
├── method_b/
│   ├── mcp_client.py               # client MCP stdio + transcript JSONL
│   └── run_method_b.py             # méthode B : 16 appels MCP rejouables
├── render_views.py                 # rendus Cycles hero/detail/foot depuis un .blend
├── inspect_glb.py                  # inspection GLB indépendante (stdlib)
├── make_manifests.py               # manifestes, provenance, validation, résultats consolidés
├── make_comparison_sheets.py       # planches A|B côte à côte + contrôle pixel
├── godot_validation/               # projet Godot 4.7.2 Forward+ isolé (scène, test, GLB, spec)
├── skills_evidence/                # sorties JSON des outils EL4CTEO + gel du venv MCP
├── method_a/last_build.log, method_b/last_run.log
└── qualification_results.json
```

## 2. Prérequis

- Blender **5.3.0** : `C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`.
- Godot **4.7.2** : `C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`.
- Python 3.12 avec `numpy`, `Pillow` (déjà présents sur le poste pour les scripts de matériaux/manifests/planches).
- `uv` 0.12.15 (`C:\Users\scott\.local\bin\uv.exe`) et Node.js ≥ 18 pour installer les skills EL4CTEO.
- Pour la méthode B : venv temporaire avec `mcp-for-blender==2.6.7` (PyPI), `mcp` 1.30.0, `httpx` 0.29.0 (voir `docs/qualification/ost-tech-02/logs/mcp_venv_freeze.txt`).

## 3. Reconstruire la variante A (headless)

Depuis la racine du worktree :

```powershell
$blender = 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe'
$tool = 'tools\blender_qualification\ost_tech_02'
$assetA = 'prototypes\fps-sandbox\assets\environment\construction\ost_tech_02\variant_a'
& 'C:\Users\scott\AppData\Local\Programs\Python\Python312\python.exe' -X utf8 `
  "$tool\materials\prepare_iron_textures.py"
& $blender --background --factory-startup --python-exit-code 1 `
  --python "$tool\method_a\build_variant_a.py" -- `
  --out-dir "$assetA\report" `
  --glb "$assetA\glb\ostravon-ostech02-bridge-bay-a-v1.glb" `
  --blend "$assetA\source\ostravon-ostech02-bridge-bay-a-v1.blend"
```

Sortie attendue : `OST_TECH_02_A_OK triangles=5088 materials=5 bbox_godot=[2.0, 2.5, 2.0]`. Les graines sont fixes ; la géométrie et les matériaux sont déterministes.

## 4. Rejouer la variante B via MCP

1. Créer un venv temporaire et installer le paquet PyPI (pas le clone Git éditable, voir rapport MCP) :

```powershell
$tmp = Join-Path $env:TEMP 'ost-tech-02'
uv venv --python 'C:\Users\scott\AppData\Local\Programs\Python\Python312\python.exe' "$tmp\venv"
uv pip install --python "$tmp\venv\Scripts\python.exe" 'mcp-for-blender==2.6.7'
```

2. Copier `external\mcp-for-blender\addon.py` (ou l'addon 2.9 du paquet) dans un profil Blender isolé `$tmp\blender\scripts\addons\addon.py`, puis activer l'addon avec `BLENDER_USER_CONFIG` et `BLENDER_USER_SCRIPTS` pointant sous `$tmp\blender` (ne pas toucher au profil global).
3. Lancer Blender 5.3.0 en interface avec ce profil isolé et les variables `DISABLE_TELEMETRY=true`, `BLENDER_MCP_DISABLE_TELEMETRY=true`, `MCP_DISABLE_TELEMETRY=true`, `BLENDERMCP_NO_UPDATE_CHECK=1`, `BLENDER_MCP_SAFE_MODE=1`. Vérifier que seul `127.0.0.1:9876` écoute.
4. Depuis la racine du worktree :

```powershell
& "$tmp\venv\Scripts\python.exe" -X utf8 `
  "$tool\method_b\run_method_b.py" --python "$tmp\venv\Scripts\python.exe" --port 9876
```

Sortie attendue : `OST_TECH_02_B_OK triangles=5088 materials=5 bbox_godot=[2.0, 2.5, 2.0] ... calls=16`. Le script réécrit `variant_b/report/transcript.jsonl`, `stats.json`, `timing.json`, le `.blend`, le GLB et les captures `look`. **La variante B dépend de la session Blender vivante** ; ne pas l'utiliser comme source de vérité hors de cet environnement.

## 5. Valider et capturer dans Godot

Le projet isolé est `tools/blender_qualification/ost_tech_02/godot_validation/`. Après reconstruction des GLB, les copier dans `godot_validation/assets/environment/construction/ost_tech_02/variant_a|b/glb/` (mêmes noms de fichiers), puis :

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$mini = 'tools\blender_qualification\ost_tech_02\godot_validation'
& $godot --headless --path $mini --import
& $godot --headless --path $mini --script res://tests/construction_ost_tech_02_validation.gd
& $godot --path $mini --resolution 1280x720 res://labs/construction_compare_ost_tech_02.tscn -- `
  --capture --outdir="$PWD\docs\qualification\ost-tech-02\captures\godot"
```

Attendu : `OST-TECH-02 Godot validation: 96 passed, 0 failed.` puis 6 fichiers PNG. Sans `--capture`, la scène reste ouverte pour la recette humaine.

## 6. Contrôles Blender Skills (facultatifs, méthode B)

Avec `BLENDER_EXE` pointant sur Blender 5.3.0 et les 6 skills installées localement dans `.opencode/skills/` :

```powershell
$runner = '.opencode\skills\blender-core\scripts\run_in_blender.py'
$py = 'C:\Users\scott\AppData\Local\Programs\Python\Python312\python.exe'
$blendB = '<worktree>\prototypes\fps-sandbox\assets\environment\construction\ost_tech_02\variant_b\source\ostravon-ostech02-bridge-bay-b-v1.blend'
$objs = 'Posts','Beams','DeckPlanks','Guardrails','CrossBraces','KneeBraces','Ironwork'
& $py $runner --blend $blendB --tool mesh_stats -- --objects $objs
& $py $runner --blend $blendB --tool qa_check -- --objects $objs --profile game --eps 0.001 --tol 0.002
& $py $runner --blend $blendB --tool texel_density -- --objects $objs --res 512
& $py $runner --blend $blendB --tool review_shots -- --objects $objs --out '<out>.png' --views front right top three_quarter --mode material --res 512
& $py $runner --empty --tool check_export -- --file '<glb>' --dimensions 2.0 2.0 2.5 --tolerance 0.001 --max-tris 12000 --max-materials 5 --require uv materials textures
```

## 7. Régénérer manifests, provenance et planches

```powershell
$py = 'C:\Users\scott\AppData\Local\Programs\Python\Python312\python.exe'
& $py -X utf8 "$tool\make_manifests.py"
& $py -X utf8 "$tool\make_comparison_sheets.py"
& $py -X utf8 "$tool\inspect_glb.py" "$assetA\glb\ostravon-ostech02-bridge-bay-a-v1.glb" --out "$assetA\report\glb_inspection.json" --summary
```

Rendus Blender (pour chaque variante) :

```powershell
& $blender --background "$asset\source\ostravon-ostech02-bridge-bay-<a|b>-v1.blend" `
  --python-exit-code 1 --python "$tool\render_views.py" -- `
  --out-dir "docs\qualification\ost-tech-02\captures\blender\variant_<a|b>" --views hero,detail,foot
```

## 8. Pièges connus

- Installer `mcp-for-blender` depuis **PyPI 2.6.7**, pas en éditable depuis le clone Git (qui n'a pas `config.py`).
- Le safe mode refuse `global`, les alias d'import, les appels de paramètres fonctionnels et les cibles d'appel calculées ; `bridge_core.py` est écrit pour rester compatible.
- Godot écrit les réponses du runner dans la console ; les journaux capturés par `Tee-Object` PowerShell 5 peuvent être en UTF-16. `make_manifests.py` gère ce cas pour `validation_test.log`.
- Ne pas lancer l'import Godot de ce projet dans le lab forestier ni dans un worktree de production ; le sous-projet `godot_validation` est autonome.
