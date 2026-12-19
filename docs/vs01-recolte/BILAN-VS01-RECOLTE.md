# Bilan de mission — Ostravon VS01 « Récolte au sol » (orties et galets)

Date : 19 décembre 2026. Worktree : `Jeux vidéo/_worktrees/ostravon-vs01-env`
(HEAD `a8121a8`, branche `integration/first-playable-v0.4`). Aucun commit, push,
merge, nouveau lab ni téléchargement. La V0.5.1 source et les autres worktrees
n'ont pas été touchés.

## 1. Résultat en une page

- Patch VS01 appliqué et vérifié (`git apply --check`, `git apply`,
  `git apply --reverse --check`), après sauvegarde et contrôle d'intégrité des
  5 fichiers existants qu'il modifie (0 écart de hash, 6 fichiers ajoutés absents
  avant patch).
- Import Godot 4.7.2 réussi, 0 erreur script/shader. Les 7 suites demandées
  passent en headless (`--fixed-fps 60`), les modes `-- --v05-opening` et
  `-- --legacy-opening` aussi (9/0 chacun), et `vs01_ground_interaction_test`
  passe en fenêtré réel D3D12 Forward+ (8/0).
- Recette réelle filmée en une prise continue de 39,37 s (2362 images, 1920×1080,
  60 i/s, H.264) : `vs01-recolte-prise-continue.mp4`. Elle part du menu principal
  par un clic réel, mains vides et sac vide, sans téléportation ni injection ;
  58 contrôles PASS, 0 FAIL, sortie 0.
- Un test complémentaire `tests/vs01_ground_recipe_test.gd` (75 assertions)
  couvre en fenêtré réel D3D12 les points qui ne sont pas mis en scène dans la
  prise continue (refus derrière un mur, sac plein, priorités marchand/établi,
  fondation couvrant une ressource intacte et une déjà prise) : 75/0 en headless
  et 75/0 en fenêtré.
- Deux limites sont signalées sans être masquées : (a) une partie des instances
  VS01 visibles n'est pas ciblable (centre d'AABB enterré ou masqué par un
  collider `Vs01Colliders`) ; (b) dans la prise 1920×1080, la branche classique
  initiale d'id 1 est tombée sous le terrain, contournée en prenant la branche
  classique id 2, stable. Détail et mesures en section 6.
- Le jeu a été relancé depuis le menu et laissé ouvert au départ, bindings par
  défaut (voir section 9).

## 2. Environnement et isolation

- Godot : `C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe`
  (4.7.2.stable.official.ed1daf0bf). GPU : NVIDIA GeForce RTX 5070, D3D12 12_0,
  Forward+.
- `APPDATA` et `LOCALAPPDATA` isolés pour chaque campagne (dossiers temporaires
  dédiés), donc aucune préférence utilisateur réelle modifiée.
- Projet : `prototypes/fps-sandbox` sous `ostravon-vs01-env`.
- Archive extraite dans `C:\Users\scott\AppData\Local\Temp\opencode\ostravon-vs01-recolte\`
  (`MISSION-OPENCODE.md`, `vs01.patch`). Le patch porte le SHA-256
  `5099077ef3f465b6b9ab326401e14f77b4833923bd3a92da2ea17ac81c67dc93`.

## 3. Sauvegarde et application du patch

- Sauvegarde pré-intervention :
  `Sauvegardes-Ostravon\vs01-pre-recolte-20261219\` (`files/` avec les 5 fichiers
  existants, `SHA256SUMS.txt`, `VERIFY.txt`, `RESTORE.md`, `vs01.patch`).
  `VERIFY.txt` : `touched_existing=5`, `added_by_patch_absent_before=6`,
  `hash_mismatches=0`, `verified=True`.
- Fichiers existants modifiés par le patch : `vs01_environment.gd`,
  `world_lab_v02.gd`, `world_item_field.gd`, `primitive_survival.gd`,
  `tests/scenarios.txt`. Fichiers ajoutés par le patch (6) :
  `ground_harvest.gd` + `.uid`, `ground_harvest_test.gd` + `.uid`,
  `vs01_ground_interaction_test.gd` + `.uid`.
- Commandes exécutées depuis la racine du worktree, avec le chemin absolu du
  patch : `git apply --check` (OK), `git apply` (OK),
  `git apply --reverse --check` (OK, preuve d'application complète).
- Aucun fichier runtime du patch n'a été modifié après application. Les autres
  modifications locales préexistantes du worktree n'ont pas été touchées.
  Restauration possible via `RESTORE.md` (sans reset ni stash).

## 4. Validation demandée

Toutes les suites ont tourné avec `--headless --path <projet> --fixed-fps 60
--script res://tests/<suite>.gd`, préférences isolées. Les journaux complets et
les rapports JSON sont dans `validation/` et `journaux/`.

| Contrôle | Résultat | Erreurs script/shader | Durée | Journal |
|---|---|---|---|---|
| Import `--headless --import` | exit 0 | 0 | — | `validation/import.log` |
| `ground_harvest_test` | 23 passed, 0 failed | 0 | 0,4 s | `validation/headless-ground_harvest_test.log` |
| `vs01_ground_interaction_test` | 8 passed, 0 failed | 0 | 13,3 s | `validation/headless-vs01_ground_interaction_test.log` |
| `vs01_environment_test` | 34 passed, 0 failed | 0 | 12,0 s | `validation/headless-vs01_environment_test.log` |
| `first_playable_rectte_test` | 51 passed, 0 failed | 0 | 13,9 s | `validation/headless-first_playable_rectte_test.log` |
| `first_playable_v05_traversal_test` | 56 passed, 0 failed | 0 | 21,4 s | `validation/headless-first_playable_v05_traversal_test.log` |
| `first_playable_threshold_rays_test` | 29 passed, 0 failed | 0 | 12,2 s | `validation/headless-first_playable_threshold_rays_test.log` |
| `first_playable_construction_tps_test` | 19 passed, 0 failed | 0 | 12,4 s | `validation/headless-first_playable_construction_tps_test.log` |
| `vs01_environment_test -- --v05-opening` | 9 passed, 0 failed | 0 | 7,2 s | `validation/headless-vs01_environment_test-v05-opening.log` |
| `vs01_environment_test -- --legacy-opening` | 9 passed, 0 failed | 0 | 7,2 s | `validation/headless-vs01_environment_test-legacy-opening.log` |
| `vs01_ground_interaction_test` fenêtré D3D12 | 8 passed, 0 failed | 0 | 18,2 s | `validation/windowed-vs01_ground_interaction_test.log` |

Synthèse JSON : `validation/report-headless.json`, `validation/report-windowed.json`,
`validation/report-import.json`. Les journaux ont été inspectés au-delà du code
retour (`SCRIPT ERROR`, `SHADER ERROR`, `ERROR:`, `Parse Error`) : aucun échec.

Import final après ajout des deux scripts supplémentaires : exit 0, aucune erreur
(`journaux/import-final.log`), génération des `.uid` de
`tests/vs01_ground_recipe_test.gd` et `tools/world_lab_v02/record_vs01_ground_recipe.gd`.

## 5. Recette réelle

### 5.1 Moyens

- Outil de prise : `prototypes/fps-sandbox/tools/world_lab_v02/record_vs01_ground_recipe.gd`
  (exécuté avec `--path <projet> --fixed-fps 60`, fenêtre sans bordure
  1920×1080, préférences isolées, `OSTRAVON_RECIPE_DIR` pointant sur le dossier
  d'images). Chaque image affichée est lue depuis la texture de la fenêtre après
  `frame_post_draw` puis encodée en JPEG (images 00000 à 02361, aucune image
  manquante).
- Entrées : clic gauche réel sur le bouton du menu via `Viewport.push_input`
  (coordonnées logiques du canevas, `in_local_coords=true`) ; touches de
  déplacement maintenues via `Input.parse_input_event` ; événements discrets
  (F2, F, K, clics de frappe et clics UI) via `root.push_input` ; visée par
  `FpsController.apply_look`. Le script lit positions, prompts et contenus du sac
  pour se diriger, mais ne téléporte jamais le joueur et n'injecte aucune
  ressource ni état.
- Touche remappée : `InputBindings.rebind(&"interact", F)` en mémoire (défaut
  projet « E »), restaurée par `InputBindings.restore_defaults()` en fin de prise.
- Aucun saut ni blocage de marche dans la prise finale (0 `WALK_STUCK`).

### 5.2 Chronologie de la prise (images à 60 i/s)

| Temps | Image | Événement (journal `journaux/prise-journal.txt`) | Aperçu |
|---|---|---|---|
| 0,00–0,60 s | 0–36 | Menu principal réel, bouton « First Playable (survie primitive) » visible | `apercus/01-menu.jpg` |
| 0,70 s | 42 | Clic gauche réel sur le bouton → scène First Playable ouverte | — |
| 1,43 s | 86 | Départ : mains vides, sac vide (0 g), aucune ressource injectée ; `interact` remappé de E à F via `InputBindings` | — |
| 1,43–4,03 s | 86–242 | Panoramique puis marche réelle (touches) jusqu'au buisson historique | — |
| 4,35 s | 261 | Prompt « Buisson ligneux — Clic gauche (2 coup(s)) pour les branches » | `apercus/02-buisson-invite.jpg` |
| 4,35–6,82 s | 261–409 | Deux clics gauches réels ; au moins une branche physique tombe (statut « 2 branche(s) détachée(s) — elles tombent au sol. ») | `apercus/03-branche-buisson.jpg` |
| 7,48–8,45 s | 449–507 | Branche du buisson (id 19) visée : prompt classic « F  Branche » ; une pression F = +1 branche, uniquement cette branche retirée | — |
| 8,65–10,95 s | 519–657 | Branche classique id 1 ignorée (tombée sous le terrain, cf. §6.2) ; marche vers la branche classique id 2 à (4,80 ; 0,40 ; 18,68), prompt « F  Branche », une pression F = +1 branche | `apercus/04-branche-classique.jpg` |
| 11,15 s | 669 | Deux branches réelles en sac pour la hache primitive | — |
| 14,12–15,22 s | 847–913 | **FPS, ortie** `Nettles_nettle_tall_a[50]` (0,62 ; 0,17 ; 6,81) : prompt « Ortie — F cueillir » ; cible confirmée = instance visée ; une pression F : fibres 0→1, seule cette instance disparaît (transform zéro) | `apercus/05-fps-ortie.jpg` |
| 18,60–19,70 s | 1116–1182 | **FPS, galet** `Pebbles_rock_09[21]` (-1,94 ; -0,02 ; 19,12) : prompt « Galet — F ramasser » ; cible confirmée = instance visée ; une pression F : pierres 0→1, seule cette instance disparaît | `apercus/06-fps-galet.jpg` |
| 20,53 s | 1232 | F2 → vue troisième personne (TPS) | — |
| 21,85–23,40 s | 1311–1404 | **TPS, ortie** `Nettles_nettle_tall_a[19]` (-6,50 ; 0,28 ; 19,28) : prompt « Ortie — F cueillir » ; F : fibres 1→2, seule l'instance visée disparaît | `apercus/07-tps-ortie.jpg` |
| 25,08–27,87 s | 1505–1672 | Contournement réel d'un pin par le nord, puis **TPS, galet** `Pebbles_rock_07[8]` (-1,79 ; -0,05 ; 23,31) : prompt « Galet — F ramasser » ; F : pierres 1→2, seule l'instance visée disparaît | `apercus/08-tps-galet.jpg` |
| 28,27–30,85 s | 1696–1851 | **TPS, 2e ortie** `Nettles_nettle_medium_a[23]` (-5,69 ; -0,60 ; 24,77) : prompt « Ortie — F cueillir » ; F : fibres 2→3, seule l'instance visée disparaît | `apercus/09-tps-ortie-2.jpg` |
| 32,25 s | 1935 | F2 retour FPS, K ouvre le panneau Fabrication existant | — |
| 32,98–34,05 s | 1979–2043 | Clic réel sur la carte « CORDE » (disponible, 3/3 fibres), clic réel sur FABRIQUER : corde produite en 1,0 s | `apercus/10-fabrication-en-cours.jpg` |
| 34,28–36,37 s | 2057–2182 | Clic réel sur la carte « HACHE PRIMITIVE » (disponible), clic réel sur FABRIQUER : hache produite en 2,0 s. Contrôle : 0 corde restante, 1 hache ; les 3 fibres, 1 pierre et 2 branches issues de la récolte ont été consommées par les recettes existantes | `apercus/11-fabrication-hache.jpg` |
| 36,37–39,37 s | 2182–2361 | K referme le panneau, plan final vers la lisière ; statut « Fabriqué : Hache primitive » | `apercus/12-plan-final.jpg` |

Total : 58 lignes PASS, 0 FAIL, 2362 images, sortie 0. Le journal de sortie Godot
de la prise (`journaux/prise-sortie-godot.txt`) ne contient aucune erreur script
ni shader. La vidéo MP4 a été ré-encodée depuis les images JPEG (ffmpeg, H.264
High, CRF 27, yuv420p, BT.709 limité, `+faststart`) et contrôlée par ffprobe
(1920×1080, 60/1 i/s, 2362 images, 39,37 s) et par extraction d'images.

### 5.3 Ce que la prise continue couvre — et ce qu'elle ne met pas en scène

La prise montre le parcours organique complet : menu → buisson historique frappé
et branche ramassée à F → FPS ortie puis galet avec libellé et touche remappée,
une pression = une unité, seule l'instance visée disparaît → F2 puis TPS ortie,
galet et 2e ortie → retour FPS → fabrication de la corde et de la hache dans le
panneau existant. Le ramassage classique est montré (deux branches ramassées à F
sans interférence de la récolte au sol).

Les points suivants ne sont pas mis en scène dans la prise continue, car ils
demandent un aménagement ou un état non disponible au départ (mur de test, sac
rempli à 20 kg, établi et marteau fabriqués, marchand au Refuge, fondation
couvrant deux instances proches) ; ils sont validés par le test fenêtré réel
décrit en section 6.1, avec de vraies entrées clavier/souris.

## 6. Vérifications complémentaires et écarts

### 6.1 Test de recette complémentaire `tests/vs01_ground_recipe_test.gd`

Fichier ajouté hors patch (675 lignes, étend `first_playable_rectte_test.gd`),
inscrit dans `tests/scenarios.txt` (`suite|vs01_ground_recipe_test|300`).
Le positionnement du joueur et le stockage du sac servent uniquement au décor
des vérifications ; chaque récolte, pose, pose de pièce, ramassage, refus et
démontage résulte d'événements clé/souris réels.

- Headless `--fixed-fps 60` : **75 passed, 0 failed**, sortie 0
  (`journaux/test-recette-headless.log`).
- Fenêtré réel D3D12 12_0 Forward+, `--fixed-fps 60` : **75 passed, 0 failed**,
  sortie 0, aucune erreur (`journaux/test-recette-fenetre-d3d12.log`).
- Points couverts : menu réel et scène First Playable ; mains et sac vides au
  départ ; `InputBindings.rebind(&"interact", F)` et libellé « F » dans les
  prompts ; FPS ortie/galet (une pression = +1, seule l'instance visée mise à
  zéro, compteur global +1) ; F2 TPS et répétition ortie/galet (+1 chacune,
  instances visées seules) ; retour FPS ; **refus derrière un mur** (prompt
  masqué, F sans effet, prompt « Galet — F ramasser » de retour après retrait
  du mur) ; **recettes existantes** (corde = 3 fibres ; hache = 1 pierre + 1
  corde + 2 branches, les fibres et pierres venant de la récolte au sol) ;
  **priorité ramassage classique** en TPS avec F remappé (branche ramassée,
  aucune instance au sol entamée) ; **priorité établi** (établi placé par clic
  réel, F sur l'établi ouvre Fabrication sans rien consommer au sol) ;
  **priorité marchand** (marchand visé, F ouvre la boutique, Échap ferme,
  aucune ressource au sol consommée) ; **fondation** (deux instances intactes
  sous une même empreinte, la première récoltée à F, fondation posée par clic
  réel couvrant les deux, les deux masquées, la récoltée reste zéro, démontage
  par clic droit réel avec remboursement du bois, sortie du mode pose par X,
  drapeaux de couverture effacés, seule l'intacte revient et reste récoltable,
  la déjà prise ne réapparaît pas) ; **sac plein** (rempli à 19 990/20 000 g :
  ortie puis galet restent visés, F refuse, statut « Ramassage impossible »,
  prompt conservé) ; restauration des bindings par défaut.

### 6.2 Écart produit observé — instances VS01 visibles mais non ciblables

Constaté pendant la mise au point de la prise : le réticule est sur la ressource
et le prompt n'apparaît pas. Trois cibles initialement choisies par le robot
étaient concernées (galet `Pebbles_rock_07[35]`, galet `Pebbles_rock_09[4]`,
ortie `Nettles_nettle_tall_a[24]`).

- Sonde `sondes/probe_harvestable.gd` (headless, `--fixed-fps 60`) : sur les
  37 instances VS01 à moins de 14 m du spawn (20 orties, 17 galets), en essayant
  8 directions × 4 rayons (0,80 / 0,95 / 1,15 / 1,35 m) depuis un sol posé par
  raycast, en visant le centre de l'AABB, en FPS et en TPS, avec vérification du
  prompt et de l'instance retournée par `_ground_target()` : **21 instances
  ciblables (14/20 orties, 7/17 galets)**, 21 également relevées en TPS
  (journal `sondes/probe_harvestable.log`).
- Sonde `sondes/probe_stands2.gd` (même dispositif, une position à 1,15 m au
  sud) : pour `Pebbles_rock_07[35]`, le rayon œil→centre touche `Terrain3D` à
  (-1,870 ; -0,017 ; 4,995), à 2,033 m d'un centre situé à 2,073 m (le centre de
  l'AABB, y = -0,050, est sous la surface de collision) ; pour
  `Pebbles_rock_09[4]`, `Terrain3D` est touché à 1,744 m pour un centre à
  1,746 m ; pour `Pebbles_rock_07[11]`, `Terrain3D` à 2,183 m pour 2,193 m.
  Pour l'ortie `Nettles_nettle_tall_a[24]`, le rayon est bloqué par
  `Vs01Colliders` à 1,895 m du centre (2,470 m), sans amélioration en surélevant
  la cible de 0,25 ou 0,50 m (journal `sondes/probe_stands2.log`).
- Cause côté code du lot : `systems/primitive/ground_harvest.gd:34` prend le
  centre de l'AABB (`box.get_center()`) et `ground_harvest.gd:43` exige
  `ground_point_visible(origin, point)` et `ground_point_visible(eye, point)` ;
  `world_item_field.gd:209` teste un rayon vers ce point exact. Pour les petits
  galets dont le centre est enterré, le rayon touche le terrain avant le centre,
  et la ressource reste inatteignable quelle que soit la direction.
- Non corrigé : la logique runtime du patch n'a pas été modifiée (mission de
  validation du lot tel que fourni, aucun commit). Les tests fournis ne
  détectent pas ce cas car ils retiennent la première instance dont le prompt
  répond. Les cinq cibles de la vidéo ont été vérifiées ciblables avant la prise.
  Piste à arbitrer si le lot doit être repris : point de visée/contrôle surélevé
  (par exemple partie haute de l'AABB) ou recalage des poses de galets.

### 6.3 Écart de prise — branche classique initiale id 1 tombée sous le terrain

Dans la prise 1920×1080, la branche classique initiale d'id 1 (prévue à
(2,60 ; 0,03 ; 13,09) au chargement) est retrouvée à
`(4,327 ; -98,996 ; 15,791)` dès l'image 519 (hauteur de terrain locale 0,19 m),
donc inatteignable ; en visant son centre, la caméra plonge dans le sol et aucun
prompt n'apparaît. Le robot détecte tout dépôt à plus de 3 m sous le terrain et
l'ignore (`CLASSIC_SKIP id=1 fell below the terrain`), puis ramasse la branche
classique id 2, stable à (4,80 ; 0,40 ; 18,68), avec le prompt « F  Branche » et
une pression F (images 621 à 657). Le mécanisme est antérieur au lot VS01 (le
patch ne touche pas la physique des dépôts classiques) et n'a pas été corrigé.
Sonde `sondes/probe_branch_drift.gd` : en headless et en fenêtré 1152×648, les
quatre branches classiques restent à leur position initiale jusqu'à l'image 720 ;
la chute n'a pas été reproduite dans ces deux configurations, seulement observée
dans la prise 1920×1080.

### 6.4 Autres points à signaler

- Taille des nouveaux fichiers : `tests/vs01_ground_recipe_test.gd` 675 lignes,
  `tools/world_lab_v02/record_vs01_ground_recipe.gd` 691 lignes, au-delà du
  seuil de vigilance de 500 lignes d'`AGENTS.md` (outils d'automatisation à
  nombreux assistants, non refactorisés pour rester dans le périmètre).
- Dans la séquence TPS « ortie » (aperçu 07), le feuillage d'un pin traverse
  partiellement la caméra d'épaule ; le prompt, la cible et la récolte restent
  valides. Point cosmétique de la caméra TPS existante, non spécifique au lot.
- La visée du robot utilise l'API `apply_look` du contrôleur (pas de mouvement
  souris OS) ; les clics, F2, F et K sont des événements clavier/souris réels
  poussés dans le viewport. Aucune écriture d'état de jeu n'est faite par le
  robot.
- La capture vidéo est silencieuse (aucune piste audio) ; les images sont prises
  au rythme fixe de 60 i/s.

## 7. Changements supplémentaires par rapport au patch (tous non commités)

| Chemin | Nature |
|---|---|
| `prototypes/fps-sandbox/tests/vs01_ground_recipe_test.gd` + `.uid` | Ajouté : test de recette complémentaire (75 assertions) |
| `prototypes/fps-sandbox/tests/scenarios.txt` | Modifié : +1 ligne `suite|vs01_ground_recipe_test|300` (inscription obligatoire pour `run_all`, le lanceur refusant toute suite non listée) |
| `prototypes/fps-sandbox/tools/world_lab_v02/record_vs01_ground_recipe.gd` + `.uid` | Ajouté : outil de prise continue 1920×1080 |
| `docs/vs01-recolte/` | Ajouté : livraison (vidéo, bilan, aperçus, journaux, sondes) |

Aucun autre fichier du worktree n'a été édité par cette mission. Les fichiers
runtime du patch sont restés tels qu'appliqués.

## 8. Commandes de reproduction

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$project = '<ostravon-vs01-env>\prototypes\fps-sandbox'
$env:APPDATA = '<dossier isolé>\appdata'; $env:LOCALAPPDATA = '<dossier isolé>\localappdata'

# Validation demandée
& $godot --headless --path $project --import
foreach ($suite in 'ground_harvest_test','vs01_ground_interaction_test','vs01_environment_test',
        'first_playable_rectte_test','first_playable_v05_traversal_test',
        'first_playable_threshold_rays_test','first_playable_construction_tps_test') {
    & $godot --headless --path $project --fixed-fps 60 --script "res://tests/$suite.gd"
}
& $godot --headless --path $project --fixed-fps 60 --script res://tests/vs01_environment_test.gd -- --v05-opening
& $godot --headless --path $project --fixed-fps 60 --script res://tests/vs01_environment_test.gd -- --legacy-opening
& $godot --path $project --rendering-method forward_plus --fixed-fps 60 --script res://tests/vs01_ground_interaction_test.gd

# Test complémentaire (headless puis fenêtré réel)
& $godot --headless --path $project --fixed-fps 60 --script res://tests/vs01_ground_recipe_test.gd
& $godot --path $project --rendering-method forward_plus --fixed-fps 60 --script res://tests/vs01_ground_recipe_test.gd

# Prise continue réelle
$env:OSTRAVON_RECIPE_DIR = '<dossier images>'
& $godot --path $project --fixed-fps 60 --script res://tools/world_lab_v02/record_vs01_ground_recipe.gd

# Encodage
ffmpeg -y -framerate 60 -start_number 0 -i "<dossier images>\frame_%05d.jpg" `
  -vf "scale=out_color_matrix=bt709:out_range=limited,format=yuv420p" `
  -c:v libx264 -preset slow -crf 27 -color_primaries bt709 -color_trc bt709 `
  -colorspace bt709 -color_range tv -movflags +faststart -r 60 -an `
  "docs\vs01-recolte\vs01-recolte-prise-continue.mp4"
```

## 9. Partie laissée ouverte

À l'issue des validations, le jeu a été relancé avec les préférences réelles et
les bindings par défaut. Le menu principal réel est chargé, puis le bouton
« First Playable (survie primitive) » est activé par son signal `pressed` via un
petit script de lancement temporaire (hors dépôt), qui laisse ensuite la
SceneTree tourner sans jamais quitter : aucune touche, aucun clic et aucune
écriture d'état ne sont envoyés au jeu après l'ouverture de la scène. Une
première instance ouverte par un clic souris réel est restée sur le menu (poste
utilisé simultanément dans le navigateur) et a été arrêtée au profit de cette
instance unique, vérifiée sur `WorldLabV02FirstPlayable`.

Processus laissé ouvert : PID 17824, fenêtre « Ostravon FPS Sandbox (DEBUG) »
(handle 10165652), répondant, scène First Playable au point de départ, mains
vides, sac vide, hotbar vide. Contrôle visuel : `apercus/13-etat-final.png` et
détail dans `docs/vs01-recolte/ETAT-FINAL.txt`.
