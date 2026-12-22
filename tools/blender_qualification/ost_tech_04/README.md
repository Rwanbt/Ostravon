# OST-TECH-04 — scripts Quality Loop V0.1

Prérequis : Blender 5.3.0 (`C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`), Godot 4.7.2 (`C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`), Python 3.12 système avec numpy + Pillow. Les scripts héritent de `bridge_core.py` et `render_views.py` d'OST-TECH-02, laissés intacts.

## 1. Textures dérivées (déterministes)

```powershell
py -X utf8 tools\blender_qualification\ost_tech_04\make_derived_textures.py
```

Écrit dans `prototypes/fps-sandbox/assets/environment/construction/ost_tech_04/quality_loop_v01/materials/` : `b2_pine_silver`, `b2_pine_damp`, `b2_end_grain_dark` (bois), `iron_forged_v2` (fer étalonné OST-TECH-02, utilisé par C1/C2), `iron_forged_v3` (fer procédural FFT, seed 20261221, utilisé par C3) et `derived_manifest.json`.

## 2. Reconstruire un cycle (Blender headless)

```powershell
$wt = 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\_worktrees\ost-tech-02'
$ast = "$wt\prototypes\fps-sandbox\assets\environment\construction\ost_tech_04\quality_loop_v01"
& 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' --background --factory-startup --python-exit-code 1 `
  --python "$wt\tools\blender_qualification\ost_tech_04\quality_loop_v01.py" -- `
  --loop-cycle 3 --out-dir "$ast\cycle3\report" `
  --glb "$ast\cycle3\glb\ostravon-ostech04-bridge-bay-ql-c3.glb" `
  --blend "$ast\cycle3\source\ostravon-ostech04-bridge-bay-ql-c3.blend"
```

(`--loop-cycle` et non `--cycle` : Blender interprète `--cycle` comme préfixe ambigu de `--cycles-*`.) Cycles 1, 2, 3 reproductibles ; sortie attendue `OST_TECH_04_QL_OK cycle=N triangles=… materials=7 bbox_godot=[2.0, 2.5, 2.0]`.

Rendus Cycles d'un `.blend` :

```powershell
& 'C:\Program Files\Blender Foundation\Blender 5.3\blender.exe' --background "$ast\cycle3\source\ostravon-ostech04-bridge-bay-ql-c3.blend" `
  --python-exit-code 1 --python "$wt\tools\blender_qualification\ost_tech_02\render_views.py" -- `
  --out-dir "$env:TEMP\ql-c3" --views detail,hero
```

## 3. Godot : import, test, captures, perf

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$gv = "$wt\tools\blender_qualification\ost_tech_02\godot_validation"
# copier les GLB de cycle vers $gv\assets\environment\construction\ost_tech_04\ql_c1.glb, ql_c2.glb, ql_c3.glb
& $godot --headless --path $gv --import
& $godot --headless --path $gv --script res://tests/quality_loop_ost_tech_04_validation.gd      # 91 passed, 0 failed
& $godot --path $gv --resolution 1280x720 res://labs/quality_loop_compare_ost_tech_04.tscn -- `
  --capture --outdir="$env:TEMP\ql-godot" --best=res://assets/environment/construction/ost_tech_04/ql_c3.glb --prefix=c3
& $godot --path $gv --resolution 1280x720 res://labs/quality_loop_compare_ost_tech_04.tscn -- `
  --perf --best=res://assets/environment/construction/ost_tech_04/ql_c3.glb --prefix=c3
```

Sans arguments, la scène s'ouvre pour la recette humaine (touches 1–6, Échap). Restaurer une version antérieure = passer `--best=…/ql_c1.glb --prefix=c1`.

## 4. Planches comparatives

```powershell
py -X utf8 tools\blender_qualification\ost_tech_04\make_sheets.py `
  --ost-tech-02-docs docs\qualification\ost-tech-02 `
  --blender-tmp <temp-renders> --godot-tmp <temp-godot> `
  --out docs\qualification\ost-tech-04\captures
```

## 5. Blender MCP durable

Voir `blender_mcp/README.md`.

## Garde-fous déterministes Quality Loop 0.2 (21/12/2026)

- `quality_loop_gate.py` : préfiltre local (`prefilter`), contrat de réussite (`check-contract`), préfiltre Godot `--check-only` avec preuve d'immutabilité des scripts (`godot-check`).
- `quality_loop_contract.example.json` : modèle de contrat à remplir avant intervention.
- `test_quality_loop_gate.py` : fixtures locales (6 cas de préfiltre + contrat + Godot check-only), 0 échec attendu.
- Rappel : différence visuelle ≠ amélioration ; critique IA facultative et bornée ; validation humaine distincte.

## 6. Compléments Quality Loop 0.2 (22/12/2026 — EXP-ASSET-01, arbitrages 4 et 5)

- `quality_loop_review.py` : `init` (contrat + hash cible + `CURRENT.json`), `packet` (paquet juge anonymisé : ordre 1, ordre 2 inversé, paire nulle parent-vs-parent ; clé hors du dossier `judge/`), `adjudicate` (promotion seulement si gain sans régression, paire nulle `tie`, pas de biais de position ; sinon `REJECT_*` et `CURRENT` conservé ; registre `rounds.jsonl` append-only ; arrêt après 2 non-gains ou plafond d'itérations), `level` (`deterministic` / `targeted` / `critical`), `stop-check` (combine arrêt Quality Loop et garde de consommation).
- `consommation_garde.py` : `evaluate` / `gate` / `stop-report` / `interrupt`. Budget JSON par mission (`consommation_budget.example.json`) : alerte, préparation à l'arrêt, arrêt, réserve pour l'étape suivante. Lit en lecture seule `~/.local/share/opencode/opencode.db` (`session_v2`, session racine + sous-agents) ; `tokens_cache_read`, coût et quota Go sont rapportés à part ; télémétrie indisponible ⇒ refus par défaut ou estimation explicite. Interruption garantie **entre les étapes** seulement ; l'arrêt en cours de génération passe par `session.interrupt` côté orchestration.
- Tests : `test_quality_loop_gate.py`, `test_quality_loop_review.py`, `test_consommation_garde.py` (0 échec chacun), plus essais réels sessions courtes documentés dans `Exp-Asset-01/lots-d/RESULTATS-TESTS-COUPE-CIRCUIT.md`.
- Procédure : `docs/qualification/ost-tech-04/PROCEDURE-QUALITY-LOOP-V0.1.md` §13 (origine des mécanismes : fork `kvnloo/dream-loop`, MIT `fcce4865`, réimplémentation stdlib sans dépendance POSIX/Hermès ; statut adopté/implémenté/testé/intégré/à qualifier).
