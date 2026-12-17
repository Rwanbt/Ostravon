# Construction Lab — intégration expérimentale B.2 (kit pilote pin fumé + cordages)

> **Statut : expérimental, validation artistique et fonctionnelle humaine en
> attente.** Le contrat dimensionnel V2 (`2.0.0-review`) est retenu par Scott
> après la recette P0.1.5 (16 OK, 0 AM, 0 KO, 0 NT) et reste soumis à
> validation commune avec Erwan avant adoption définitive. Aucun pack final,
> aucune production B.2 massive, aucun asset B.1 modifié, aucun système
> dynamique de cordages, aucune toiture, aucune intégrité structurelle avancée,
> aucun P0.2.

## Lancement

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$proj = '<chemin>/Ostravon-construction-b2/prototypes/fps-sandbox'
& $godot --path $proj res://labs/construction_lab/construction_recette_b2.tscn
```

Contrôles identiques à P0.1.5 : `V` caméra libre/FPS, `T` joueur sous la caméra,
`F3` debug, `B` radial (les variantes `Mur — planches verticales` et
`Mur — rondins refendus` y figurent), `M` modes, `R` rotation, `Tab` ancre,
clic gauche poser, clic droit démonter, `Échap` libérer la souris.

## Scène et intégration

- `construction_recette_b2.tscn` : **143 pièces** de contrat construites par le
  registre réel (pas une galerie statique) + **7 labels** + **8 prototypes de
  cordage indépendants** placés statiquement aux nœuds + zone libre vide.
  Répartition : 23 fondations, 26 planchers, 9 murs A, 12 murs B, 13 murs C,
  2 demi-murs, 38 poteaux, 9 poutres 2 m, 1 poutre 1 m, 3 portes, 5 fenêtres,
  1 escalier, 1 ouverture. Départ FPS devant la cabane.
- `construction_profiles_b2.json` : 15 profils = 13 profils V2 + variantes
  `wall_vertical` et `wall_halflog` (mêmes dimensions, ancres et collisions que
  `wall`). Les 8 profils produits portent un `model` GLB B.2 (`visual_kit:
  b2_pilot`) ; les 7 profils non produits (porte, fenêtre, demi-mur, escalier,
  ouverture de plancher, petit plancher, établi) gardent le kit provisoire
  P0.1.5 (`visual_kit: provisional_p015`), volontairement distinct.
- `construction_material_library_b2.gd` : 5 `StandardMaterial3D` partagés
  (`b2_pine_smoked`, `b2_pine_worn`, `b2_end_grain`, `b2_bark`, `b2_hemp_rope`)
  et 20 cartes 512 px sous `assets/environment/construction/b2/materials/`. Les
  GLB restent portables avec leurs cartes embarquées ; à l'exécution, les
  surfaces sont remplacées par la bibliothèque partagée et les références de
  matériaux embarqués sont retirées des `ArrayMesh` (mémoire textures de la
  scène complète : 226,7 → 94,0 Mo mesurés).
- `construction_world_b2.gd` : les pièces produites utilisent leur GLB statique
  à taille nominale ; l'enveloppe V2 est complétée par des overlays visuels
  sans collision — rives exposées `ostravon-b2-rim-*` (largeur 0,11 m, longueur
  max 2,22 m, placées uniquement sur les côtés exposés, coin géré par les
  rives X) et raccords d'angle `ostravon-b2-corner-trim-a-v1` (0,14 × 0,14 ×
  2,50 m) aux jonctions perpendiculaires sans poteau, supprimés/restaurés
  automatiquement à l'ajout/au démontage d'un poteau. Tailles logiques,
  ancres et collisions restent celles des profils V2.
- Les pièces non modelées (porte, fenêtre, demi-mur, escalier, ouverture,
  petit plancher) gardent le kit procédural P0.1.5, y compris son extension de
  rive et ses collisions inchangées.

## Kit pilote B.2 intégré

12 GLB sous `assets/environment/construction/b2/glb/` (validation indépendante
12/12 conforme dans `assets/environment/construction/b2/validation.json`) :

| Pièce | Triangles | GLB | Matériaux |
| --- | ---: | ---: | ---: |
| Fondation `ostravon-b2-pine-foundation-a-v1` | 2 656 | 1,76 Mo | 3 |
| Plancher `ostravon-b2-pine-floor-a-v1` | 2 560 | 1,75 Mo | 3 |
| Mur A planches horizontales | 2 832 | 1,78 Mo | 3 |
| Mur B planches verticales à tasseaux | 3 072 | 1,80 Mo | 3 |
| Mur C rondins refendus | 2 016 | 1,70 Mo | 3 |
| Poteau `ostravon-b2-pine-post-a-v1` | 864 | 1,83 Mo | 3 |
| Poutre 1 m `ostravon-b2-pine-beam-1m-a-v1` | 4 256 | 1,94 Mo | 3 |
| Poutre 2 m `ostravon-b2-pine-beam-2m-a-v1` | 5 824 | 2,10 Mo | 3 |
| Cordage indépendant `ostravon-b2-rope-lashing-v1` | 2 788 | 1,93 Mo | 3 |
| Raccord d'angle technique | 336 | 1,09 Mo | 2 |
| Rive plancher technique | 336 | 1,09 Mo | 2 |
| Rive fondation technique | 288 | 1,08 Mo | 2 |

Le cordage indépendant n'a pas de profil de placement et aucun système
dynamique n'est implémenté : `construction_profiles_b2.json` déclare
`rope_dynamic_assembly: false`, et les 8 exemplaires de la scène sont des
nœuds statiques `B2RopeProp_*` auxquels la bibliothèque partagée applique le
matériau `b2_hemp_rope`.

## Vérifications automatisées et mesures

- `tests/construction_b2_test.gd` : **53/0** — contrat V2 `2.0.0-review`,
  profils B.2, manifeste/licences, validation 12/12, matériaux partagés,
  placement réel par le solveur P0.1.5 (fondation, plancher, poteau, poutres
  1 m/2 m, murs A/B/C), overlays 8 rives sur fondation+plancher isolés,
  raccord d'angle sans poteau créé puis supprimé par ajout de poteau et restauré
  au démontage, cordage indépendant, scène 143 pièces/7 labels/zone libre vide,
  FPS entrée/escalade/descente sans saut.
- `tests/construction_b2_render_test.gd` (non-headless) : **22/0** — 11 captures
  PNG non vides (ensemble, façade, angle, murs A/B/C, charpente/T, cordage,
  loft, fondations/rives, vue FPS première personne).
- `tests/construction_b2_gallery_render.gd` (non-headless) : **3/0** — galerie
  variantes de murs, composants, kit technique.
- `tests/construction_b2_metrics.gd` (non-headless) : **4/0** — métriques
  réelles (scène complète : 326 draw calls, 620 836 primitives, 94,0 Mo de
  textures, 236,8 Mo vidéo, frame moyenne 0,832 ms HUD masqué/vsync off,
  viewport logique 1152 × 648).
- Mesure paire B.1 (mur + poutre 2 m) vs B.2 : draw calls max 39 → 15,
  primitives 49 588 → 8 756, textures 191,8 → 74,3 Mo, vidéo 221,0 → 95,2 Mo ;
  pas de gain FPS significatif sur cette scène triviale > 1000 fps.
- Non-régression : `construction_p015_test` 80/0, `construction_p014_test`
  70/0, `construction_p013_test` 86/0, `construction_p012_test` 99/0,
  `construction_p011_test` 104/0, `construction_lab_test` 67/0,
  `craft_transaction_test` 54/0, `inventory_v2_test` 37/0,
  `harvest_transaction_test` 43/0.

## Limites

- **Validation artistique et fonctionnelle B.2 non faite** : la scène et les
  tests ne remplacent pas la revue humaine ; aucun pack final.
- Contrat V2 `2.0.0-review` : option B retenue par Scott, validation commune
  avec Erwan en attente ; 1,78 m non définitif.
- Rive exposée 0,11 m visuelle non collisionnante ; volume logique 2,00 m.
- Trim/raccord d'angle prévu pour 90° ; rotation libre 22,5° en angle non
  couverte.
- Pièces non produites conservant le kit provisoire P0.1.5, contraste visuel à
  évaluer.
- Cordage indépendant statique, sans LOD séparé ni bake normal/AO atlas 2K ;
  répétition des cartes 512 px atténuée par variantes et décalages UV mais
  perfectible.
- Aucun impact `dev`, First Playable, serveur DEV, #91, Asset Factory B.1 ou
  stash P0.2 ; aucun push ni merge du code.
