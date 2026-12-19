# First Playable V0.5.1 — La lisière du relais

Intégration de l'archive `Ostravon-V051-Lisiere.zip` (`lisiere.patch`, plan,
tests isolés) dans le véritable First Playable V0.5 local du worktree
`Ostravon-first-playable-v04`, branche `integration/first-playable-v0.4`.
Godot 4.7.2, Forward+ D3D12, APPDATA isolé. Aucun commit, push, merge, reset,
stash ni nouveau laboratoire. Les corrections V0.4.1 et la présentation V0.5
restent intactes dans leurs modes respectifs.

## Sauvegardes

- Avant intervention : `Sauvegardes-Ostravon/first-playable-v05-pre-lisiere-20261219-121932`
  — 18 fichiers suivis modifiés + 211 fichiers non suivis, diff binaire,
  archive zip des non suivis, empreintes SHA-256. Vérification : 0 écart de
  hash, 211/211 entrées zip relues, `git apply --reverse --check` = 0.
  Restauration : `RESTORE.md` du dossier.
- Après intervention : `Sauvegardes-Ostravon/first-playable-v051-lisiere-20261219-135236`
  — 19 fichiers suivis modifiés + 298 fichiers non suivis (captures, vidéo,
  documentation, outils et tests compris) ; vérification : 0 écart de hash,
  298/298 entrées zip relues, `git apply --reverse --check` = 0.

## Intégration

- `git apply --check` puis `git apply` du chemin absolu de `lisiere.patch`
  depuis la racine du worktree : application propre en une passe
  (`forest_edge.gd`, `forest_edge.gdshader`, `forest_edge_test.gd`,
  `vegetation_builder.gd`, `world_lab_v02.gd`).
- Import Godot 4.7.2 sans erreur ; UID générés par le moteur.
- `forest_edge_test` et `first_playable_v051_lisiere_test` inscrits dans
  `tests/scenarios.txt`.

## Comportement par défaut (V0.5.1)

- **Arbres** : 20 nouveaux pins récoltables `edge_pine_00..19` aux points du
  plan (9 dans un rayon de 20 m du départ), ajoutés en fin de liste sans
  modifier le manifeste de 458 lignes ni les 48 identifiants historiques.
  Identifiants de stock 3149..3168 (68 arbres : 3101..3168), trois contrats
  représentés (`ostravon-pin-eleve`, `ostravon-pine`, `ostravon-pin-trapu`),
  hauteur Terrain3D, aucun collisionneur statique résiduel, 338 pins
  décoratifs conservés.
- **Pins par cellules de 64 m** : les pins décoratifs et convertis sont
  répartis en 11 cellules (99 groupes MultiMesh) avec AABB ajustées ; le
  sandbox, le réseau et `--v05-opening` gardent leurs groupes uniques d'origine.
- **Sous-bois procédural** : 3205 plants en 116 lots (cellules de 24 m) :
  fougères à frondes arquées (10 frondes × 8 étapes, pinnules engainées),
  graminées fines (18 brins), laîches basses (11 brins), herbes basses à
  feuilles larges. Aucun collisionneur, aucune ombre portée, fondu de
  visibilité 30–46 m, AABB propre à chaque lot, un seul matériau shader de
  vent partagé. Les plants se répartissent en anneaux autour des troncs
  (fougères à l'ombre, graminées plus loin) et en touffes de plein champ pour
  casser les cercles.
- **Vent** : rafales voyageant le long d'une direction commune, balancement
  lent + tremblement des pointes, pondérés par la hauteur (alpha de couleur),
  phase et teinte propres à chaque plant. `BACKLIGHT` discret pour éviter les
  feuilles opaques trop claires.
- **Éclairage** : énergie ambiante 0,69, brouillard 0,0025 / `b4c3c8`,
  saturation 0,87, contraste 1,04, SSAO Forward+ (rayon 1,15, intensité 1,2),
  soleil 1,25 `fff1da`, fill 0,20. Aucun réglage global de qualité modifié.
- **Couvert sous construction** : les pièces de sol et structures (fondations,
  planchers, murs, poteaux, porte, escalier, établi…) masquent les plants dont
  la racine tombe sous leur empreinte (+0,22 m) ; le démontage restaure
  exactement les poses d'origine. La clairière (13 m), le sentier, les 29
  ressources et l'emprise du refuge restent réservés.

## Modes préservés

Option passée après `--` via le vrai menu :

| Mode | Arbres récoltables | Pins par cellules | Sous-bois | Éclairage | PvP |
|---|---|---|---|---|---|
| défaut (V0.5.1) | 68 (48 + 20) | oui (11 cellules) | 116 lots / 3205 plants | V0.5.1 | omis |
| `--v05-opening` | 48 | non | absent | V0.5 | omis |
| `--legacy-opening` | 48 | non | absent | V0.4.1 | présent |
| sandbox | 6 bois historiques | non | absent | origine | présent |
| réseau | 6 bois historiques | non | absent | origine | présent |

Si `--legacy-opening` et `--v05-opening` sont passés ensemble,
`--legacy-opening` l'emporte (mode V0.4.1 vérifié).

## Ajustements par rapport au patch brut

Le patch s'applique tel quel, mais ses premières captures réelles montraient
des plantes claires en lames épaisses (aspect d'agaves en plastique), des
fougères peu lisibles, un vent limité à une translation sur X et un couvert
non masqué sous les constructions.

- **Flore réécrite** : géométrie plus fine et plus dense (fougères 10 frondes ×
  8 étapes avec pinnules, graminées et laîches en brins effilés, herbes
  basses), palette d'ombre naturelle (`#1b2915` → `#668338` pour les
  fougères), 4 strates au lieu de 3, distribution aléatoire en anneaux +
  touffes, échelle et rotation variées, AABB par lot stockée explicitement.
- **Vent** : shader réécrit en coordonnées monde (rafales, balancement,
  tremblement, `BACKLIGHT` réduit à 0,18), toujours un seul matériau partagé.
- **Cellules** : 24 m au lieu de 16 m pour amortir la hausse de densité
  (116 lots pour 3205 plants, contre 106 lots pour 2969 plants dans le patch).
- **Éclairage** affiné après captures : ambiante 0,69, brouillard 0,0025,
  saturation 0,87, contraste 1,04, SSAO 1,15 / 1,2, soleil 1,25, fill 0,20.
- **Interpolation physique** : `physics_interpolation_mode = OFF` sur les
  lots de sous-bois, sinon le masquage/restauration du couvert était étalé sur
  plusieurs images par l'interpolation physique du projet (constaté en rendu
  réel fenêtré).
- **Emprise du refuge** ajoutée aux zones réservées ; les végétaux ne
  traversent ni le plancher ni les abords immédiats.
- **Masquage sous construction** implémenté dans `world_lab_v02.gd`
  (`_sync_floor_cover`, `_cover_footprints`) et `forest_edge.gd`
  (`reconcile_cover`, métadonnées `cover_local`/`cover_roots`/`cover_hidden`).
- **Tests** : `first_playable_timber_test` devient conscient du mode (les
  48 identifiants historiques, 3101..3148, 338 pins et l'espacement de 9 m des
  42 pins convertis restent vérifiés ; les 20 pins ajoutés ont leurs propres
  assertions 3149..3168, espacement ≥ 4 m, garde ≥ 3 m des ressources).
  `first_playable_construction_tps_test` attend la fabrication en temps de jeu
  (15 s) au lieu d'un nombre d'images fixe, car `scenarios.txt` le lance à
  180 i/s. Aucun invariant n'est assoupli.

## Vérifications

Toutes exécutées avec Godot 4.7.2 et un APPDATA isolé par lancement.

- **Régression V0.5.1 par défaut** : 31 suites (les 30 suites V0.5 + le
  nouveau test V0.5.1), **1629 vérifications, 0 échec**
  (`docs/first-playable-v051-captures/verification/`).
- **`first_playable_v051_lisiere_test`** (scène réelle via le menu) :
  - mode par défaut : **52/52** en headless et **52/52** en fenêtré D3D12
    Forward+ (lecture réelle des tampons MultiMesh) ;
  - `--v05-opening` : **20/20** ; `--legacy-opening` : **20/20** ;
    les deux options ensemble : **20/20** (legacy prioritaire).
  - couvre : modes, éclairage, 116 lots / 3205 plants, hauteurs Terrain3D
    à ±0,01 m, absence de plante dans les zones réservées, AABB par lot,
    matériau unique, 68 arbres, identifiants 3101..3148 et 3149..3168 sans
    doublon, collision avec les espaces de drops/bag/minage (100+)/survie
    (5000+)/marchand (698976+) inexistante, 338 pins décoratifs, 338
    collisionneurs statiques sans résidu, 29 ressources inchangées, ligne de
    vue réelle sur la première branche et la première fibre, abattage des
    3 variantes ajoutées (4 coups, souche, chute, sciage, récupération E,
    +1 bois), fondation refaite dans la clairière avec de vrais B/Entrée/clic,
    fondation sur couvert (plantes masquées puis restaurées à l'identique),
    sandbox et réseau préservés.
- **Modes préservés** : 4 suites par mode (`first_playable_region_test`,
  `first_playable_region_scene_test`, `first_playable_timber_test`,
  `first_playable_v051_lisiere_test`) : `--v05-opening` **316/316**,
  `--legacy-opening` **296/296**.
- **`forest_edge_test`** : `PASS=true` dans les trois modes (68 arbres
  planifiés, 9 à moins de 20 m, garde 5,07 m, écart 4,45 m, pente 0,236,
  3205 plants, 116 lots).
- **Réseau** (sondes inchangées) : `basic` 22 PASS / 0 échec sur 3 rôles,
  `host-mode` 12 PASS / 0 échec sur 2 rôles, `duel` 28 PASS / 0 échec sur
  3 rôles. Le script `run_arena_network_probe.ps1` renvoie `exit=1` sous
  PowerShell 5.1 parce que `$process.ExitCode` est vide avant rafraîchissement
  du handle ; les sorties des rôles rapportent 0 échec et aucun stderr.
- **Vent** : deux images à caméra fixe séparées de 0,8 s — différence moyenne
  0,29 sur 1280×720, nulle dans le ciel, quasi nulle dans le bas de l'image
  (0,001) et concentrée sur les zones de végétation (gauche/droite).
- **Audit** : 0 collisionneur ajouté, aucun changement de `project.godot`, des
  données Terrain3D ou des collisions ; aucun système météo, audio ou de
  progression ajouté ; vitrine E0.2 non importée.

## Performances

RTX 5070, Forward+ D3D12, 1280×720, vsync désactivée, 150 images
d'échauffement, 720 images mesurées par parcours après 90 images de
stabilisation ; 3 parcours déterministes sur le terrain (sentier, lisière,
approche du refuge). Rapports JSON : `performance/` des captures.

| Mode | Parcours | Médiane ms | p95 ms | p99 ms | Draws méd. | Primitives méd. |
|---|---|---|---|---|---|---|
| V0.4.1 | sentier | 2,632 | 3,186 | 3,358 | 552 | 1 277 050 |
| V0.5 | sentier | 2,718 | 3,209 | 3,285 | 538 | 1 337 184 |
| V0.5.1 | sentier | 1,347 | 1,813 | 1,967 | 712 | 1 815 875 |
| V0.5 | lisière | 2,371 | 2,933 | 3,048 | 267 | 756 240 |
| V0.5.1 | lisière | 1,222 | 1,644 | 1,735 | 405 | 1 258 774 |
| V0.5 | refuge | 2,556 | 3,073 | 3,192 | 501 | 1 126 856 |
| V0.5.1 | refuge | 1,188 | 1,637 | 1,845 | 588 | 1 306 212 |

- Deux passes complètes donnent les mêmes ordres : V0.5.1 sentier
  1,347–1,375 ms (médiane), p95 1,809–1,813 ms ; V0.5 sentier
  2,718–2,779 ms, p95 3,209–3,231 ms.
- **Lecture** : V0.5.1 est environ deux fois plus rapide en temps d'image
  malgré +32 % d'appels de dessin et +36 % de primitives sur le sentier. Les
  pins V0.5 étaient soumis en 3 MultiMesh de variante avec une AABB de carte
  de 540 m ; le découpage en 11 cellules de 64 m avec AABB ajustées retire la
  majeure partie des pins hors champ des passes caméra/ombre, ce qui compense
  largement les 116 lots de sous-bois (explication inférée des compteurs et
  des mesures ; pas de profil GPU détaillé). Le surcoût mesuré est le temps de
  construction de scène : 7,30–7,35 s contre 6,35–6,40 s (+0,9 s).
- **Couvert** : 116 lots (27 à 46 m, 31 à 38 m, 31 à 34 m, 27 à 30 m),
  3205 instances ; **pins** : 99 groupes MultiMesh dans 11 cellules de 64 m.
  Le coût n'augmente pas : ni cellule plus grande, ni SSAO désactivé, ni
  réglage de qualité modifié.

## Captures et vidéo

- `docs/first-playable-v051-captures/raw/v051|v05|v041/` : 14 captures
  appariées par mode en 1280×720 (départ, 10 m, 25 m, refuge, cour du refuge,
  forêt, clairière ; FPS et TPS), même cadrage, même résolution, même
  procédure depuis le menu.
- `docs/first-playable-v051-captures/compare/` : 14 planches avant/après
  V0.5 → V0.5.1 côte à côte avec bandeau de repérage.
- `docs/first-playable-v051-captures/walk-v051.mp4` : vidéo de marche,
  1280×720, 60 i/s, 22,2 s — panoramique au départ, marche réelle sur le
  sentier (touches de déplacement), arrêt sur la lisière boisée, marche
  jusqu'à la clairière, passage en TPS et approche du refuge.
- Outils ajoutés : `tools/world_lab_v02/measure_first_playable_performance.gd`,
  `tools/world_lab_v02/record_first_playable_walk.gd` ; outil existant
  `capture_first_playable_region.gd` étendu (`--v05-opening`, cadrages forêt
  et clairière, préfixe `v051`).

## Limites et écarts

- La qualité artistique n'est pas déclarée validée : elle attend le retour
  humain de Scott.
- Le patch comptait 106 lots / 2969 plants ; l'ajustement en compte 116 /
  3205 (cellules 24 m), avec 20 arbres récoltables et 68 au total.
- La vidéo et les captures illustrent un RTX 5070 en Forward+ ; aucun autre
  GPU n'a été mesuré.
- Aucun fichier de `docs/first-playable-v05-captures/` n'a été modifié.

## Reproduction rapide

```powershell
$godot = "C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$proj = "<worktree>\prototypes\fps-sandbox"
# APPDATA isole puis :
& $godot --headless --path $proj --editor --import
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/forest_edge_test.gd
& $godot --headless --path $proj --fixed-fps 120 --script res://tests/first_playable_v051_lisiere_test.gd
& $godot --headless --path $proj --fixed-fps 120 --script res://tests/first_playable_v051_lisiere_test.gd -- --v05-opening
& $godot --headless --path $proj --fixed-fps 120 --script res://tests/first_playable_v051_lisiere_test.gd -- --legacy-opening
# Fenetre reelle :
& $godot --path $proj --rendering-method forward_plus --fixed-fps 120 --script res://tests/first_playable_v051_lisiere_test.gd
```
