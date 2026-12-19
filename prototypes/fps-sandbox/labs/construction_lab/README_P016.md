# Construction Lab — expérimentation P0.1.6 (toiture modulaire 26°/45°)

> **Statut : expérimental, aucun contrat adopté.** P0.1.6 est une expérimentation
> isolée de toiture modulaire bâtie sur la proposition P0.1.5 (trame axiale
> 2,00 m), dans le worktree `Ostravon-construction-p016`, branche
> `exp/construction-p016`, HEAD de départ `cef369c`. Le commit P0.1.5 `cef369c`,
> le worktree P0.1.5, le worktree P0.1.4 `7f4997b`, `construction_profiles.json`,
> `construction_profiles_axis_v1.json`, l'Asset Factory B.1, `dev`, First
> Playable, le serveur DEV, #91, le stash P0.2 et les travaux Asset Factory B.2
> restent intacts et ne sont ni modifiés ni interrompus. Aucun push, aucun
> merge, aucun commit de code, aucun asset définitif, aucune intégrité
> structurelle avancée.

## 1. Lancement

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$proj = '<chemin>/Ostravon-construction-p016/prototypes/fps-sandbox'

# Scène de revue P0.1.6 (121 pièces, 6 zones, caméra libre au départ)
& $godot --path $proj res://labs/construction_lab/construction_recette_p016.tscn

# Tests headless (ajouter --fixed-fps 60 comme les suites P0.1.4/P0.1.5)
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_p016_test.gd

# Rendu réel non-headless + captures PNG
& $godot --path $proj --script res://tests/construction_p016_render_test.gd -- --outdir=<dossier absolu>
```

Contrôles du lab : mêmes commandes que P0.1.4/P0.1.5 — souris libre/capturée
(`Échap`), `V` bascule caméra libre / joueur FPS, `T` téléporte le joueur à la
caméra en vue libre, `F3` affiche les ancres/pivots/collisions, `B` ouvre le
menu radial, `M` cycle les modes (intelligent / grille / libre), `R` tourne,
`Tab` cycle les ancres, molette/clic gauche pour poser, clic droit pour
démonter ciblé, `1`–`9` sélectionnent les neuf premiers profils. Les 15 pièces
de toiture sont accessibles par le radial, catégorie **« Toits »** (8ᵉ secteur
lorsque le contrat toiture est chargé ; le radial P0.1.4/P0.1.5 garde ses 7
secteurs).

## 2. Ce qui est livré (fichiers isolés ou crochets rétrocompatibles)

- **Contrat proposé** : `systems/construction/construction_profiles_axis_v2_roof.json`
  — copie du contrat P0.1.5 + bloc `roof_contract`, 28 profils (13 profils de
  base inchangés en dimensions + 15 profils de toiture), extension des `accepts`
  de certains dessus muraux/poteaux/poutres et ajout des ancres de pignon
  `gable_join_a/b` sur les murs. Le fichier V2 P0.1.5
  `construction_profiles_axis_v1.json` n'est **pas modifié**.
- **Adaptateur monde** : `labs/construction_lab/construction_world_p016.gd`
  (étend l'adaptateur P0.1.5) — requêtes de collision convexes pour les
  colliders de toiture et tolérances de joints de toiture bornées ; les règles
  P0.1.5 (rives +0,11, coins de murs) restent héritées.
- **Lab et recette** : `construction_lab_p016.gd`, `construction_recipe_p016.gd`,
  `construction_recette_p016.tscn` — six zones de revue, 121 pièces, 6 labels.
- **Crochets partagés rétrocompatibles** :
  - `construction_catalog.gd` : `ROLES` accepte les six rôles toiture ;
    `CATEGORIES` reste les **7 catégories historiques** (tests P0.1.2
    inchangés) et `ALL_CATEGORIES` ajoute `roofs` pour la validation et le
    radial ; le radial ignore les catégories vides.
  - `construction_ui`/`construction_radial.gd` : libellé `Toits`, glyphes
    toiture, 7 secteurs pour les anciens profils, 8 pour le contrat toiture.
  - `construction_placement.gd` : filtrage optionnel par `socket` lorsque
    l'ancre cible en déclare un (profils toiture seulement). Sans `socket`,
    la sélection par normale reste strictement identique à P0.1.5.
  - `construction_piece_factory.gd` : visuels provisoires de toiture et
    colliders convexes (`convex_colliders`) ; les rôles P0.1.4/P0.1.5 gardent
    leurs visuels, boîtes et rampes d'escalier.
- **Tests** : `tests/construction_p016_test.gd`,
  `tests/construction_p016_render_test.gd`.
- **Captures réelles** : `docs/construction-p016-captures/` (8 PNG, voir §7).
- **Documentation Vault** : handoff, note de contrat toiture et session P0.1.6
  dans le vault Ostravon.

## 3. Contrat de toiture proposé (`2.0.0-roof-proposal`)

- `contract.version` : `2.0.0-roof-proposal` ; `status` :
  `proposed_experimental` ; `base_contract` : `ostravon-construction-axis-2m`
  `2.0.0-proposal` (fichier v1 conservé). Le bloc `roof_contract` porte statut
  `proposed_experimental_not_adopted`, repère, formules, pivots, ancres,
  collisions, enveloppes, accessibilité, limites connues et coordination Asset
  Factory.
- **Repère commun** : 1 unité Godot = 1 m ; +Y haut ; main droite. Pour les
  pentes, débords et chevrons : origine `bottom_center` de la boîte logique,
  **+X = direction de l'égout**, **+Z = montée (de l'égout vers le faîtage)**,
  **+Y = haut**. La face supérieure passe par l'égout à
  `y = vertical_thickness` et par le faîtage à
  `y = vertical_thickness + rise`.
- **Trame** : portée horizontale **2,00 m** par module (demi-portée 1,00 m),
  largeur d'égout **2,00 m** (demi-largeur 1,00 m), débord **0,60 m** de
  portée horizontale. Orientation modulaire 90°, libre 22,5° (contrat hérité).
- **Formules** : `rise = horizontal_run × tan(pitch)` ;
  `slope_length = horizontal_run / cos(pitch)` ;
  `vertical_thickness = 0,12 / cos(pitch)` (chevron : `0,18 / cos(pitch)`).
  - 26° : `2 × tan 26° = 0,975465 m` (portée 2,00 m) ; `1 × tan 26° = 0,487733 m`
    (demi-portée 1,00 m) ; débord 0,60 m → `0,292640 m` ; épaisseur verticale
    toiture `0,133512 m` ; dessus de faîtage sur un mur à +2,50 m :
    `2,50 + 0,133512 + 0,975465 = 3,608977 m` au-dessus du pied du mur
    (soit `2,94 + 1,108977 = 4,048977 m` depuis le sol du lab, plancher à
    +0,44 m).
  - 45° : `2 × tan 45° = 2,000000 m` ; demi-portée `1,000000 m` ; débord
    `0,600000 m` ; épaisseur verticale `0,169706 m` ; dessus de faîtage à
    `2,50 + 0,169706 + 2,00 = 4,669706 m` au-dessus du pied du mur (soit
    `2,94 + 2,169706 = 5,109706 m` depuis le sol du lab).
- **Donnée d'appui** : le dessous de collision de l'égout touche le dessus du
  mur/poteau/poutre (aucune découpe d'égout, aucune réduction de pente).

### Profils de toiture (15)

| Profil | Rôle | Format / usage | Collision |
| --- | --- | --- | --- |
| `roof_slope_2m_26`, `roof_slope_2m_45` | `roof_slope` | Pente pleine 2,00 m d'égout × portée 2,00 m ; 26° ou 45° | 1 prisme convexe 8 points |
| `roof_half_2m_26`, `roof_half_2m_45` | `roof_slope` | Demi-largeur d'égout 1,00 m × portée 2,00 m | 1 prisme convexe 8 points |
| `roof_slope_1m_26`, `roof_slope_1m_45` | `roof_slope` | Demi-portée 1,00 m × largeur 2,00 m | 1 prisme convexe 8 points |
| `roof_overhang_2m_26`, `roof_overhang_2m_45` | `roof_overhang` | Débord 2,00 m × portée horizontale 0,60 m, prolonge l'égout vers le bas | 1 prisme convexe 8 points |
| `roof_ridge_2m_26`, `roof_ridge_2m_45` | `roof_ridge` | Faîtière 2,00 m, deux bras de 0,34 m, épaisseur 0,10 m, pente adaptée | 2 prismes convexes (un par bras) |
| `roof_gable_4m_26`, `roof_gable_4m_45` | `roof_gable` | Pignon triangulaire base 4,00 m (deux portées de 2,00 m), hauteur = rise, épaisseur 0,14 m | 1 prisme convexe 6 points |
| `roof_rafter_2m_26`, `roof_rafter_2m_45` | `roof_rafter` | Chevron incliné 2,00 m × section 0,12 × 0,18 m | 1 prisme convexe 8 points |
| `roof_ridge_beam_2m` | `roof_ridge_beam` | Poutre faîtière horizontale 2,00 × 0,22 × 0,22 m | 1 boîte 2,00 × 0,22 × 0,22 m |

### Ancres et sockets

| Ancre | Profil(s) | Rôle | Accepte / socket |
| --- | --- | --- | --- |
| `wall_support` | pente, chevron | Centre dessous d'égout, normale −Y, tangente +X | Cible `wall`, `half_wall`, `door_frame`, `window_wall`, `post`, `beam` |
| `ridge_join` | pente, chevron | Centre haut de faîtage, normale +Z, tangente +Y, socket `ridge` | Cible `roof_slope` / `roof_rafter` ; la seconde pente identique est pivotée 180° autour de Y, restant à l'endroit |
| `ridge_cap` | pente | Centre haut de faîtage, normale +Y, tangente +X, socket `ridge_cap` | Cible `roof_ridge` (base de faîtière) |
| `eave_join` | pente | Bord haut d'égout, normale −Z, tangente +Y, socket `eave` | Cible `roof_overhang` (`attach_eave`) |
| `side_px`, `side_nx` | pente | Milieu de rive latérale x = ±largeur/2, normale ±X, tangente +Y, socket `side` | Cible `roof_slope` ; extension bout à bout sur 2,00 m (ou 1,00 m) |
| `attach_eave` | débord | Bord haut du débord, normale +Z, tangente +Y, socket `eave` | Cible `roof_slope` |
| `base`, `end_a`, `end_b` | faîtière | Base sur le faîtage (socket `ridge_cap`), extrémités ±1,00 m (socket `cap_end`) | `roof_slope` / `roof_ridge` ; extension 2,00 m bout à bout |
| `base` | pignon | Centre bas du triangle, normale −Y, tangente +X | Cible murs via `gable_join_a/b` |
| `base` | poutre faîtière | Centre bas, normale −Y, tangente +X | Cible `post`, `wall`, `half_wall`, `beam` |
| `end_a`, `end_b` | poutre faîtière | Extrémités ±1,00 m, normales ∓X, tangente +Y | Extension colinéaire 2,00 m ; accepte aussi `roof_rafter`/`beam` |
| `top_center` (étendu) | murs, porte, fenêtre, poutres | Dessus existant à +2,50 m / +0,22 m ; ancre P0.1.5 conservée | Accepte en plus `roof_slope`, `roof_overhang`, `roof_rafter`, `roof_ridge_beam` ; **pas** `roof_gable` |
| `top` (étendu) | poteau | Dessus existant à +2,50 m | Accepte en plus `roof_slope`, `roof_overhang`, `roof_rafter`, `roof_ridge_beam` |
| `gable_join_a`, `gable_join_b` | murs, demi-murs, porte, fenêtre | Bords haut de module à ±largeur/2, normale +Y, tangente +X | Cible `roof_gable` uniquement ; permet de centrer un pignon 4,00 m sur l'arête partagée entre deux modules de mur |

Les anciens profils ne déclarent aucun `socket` : `_candidate_anchor_options`
conserve exactement l'ancien tri par normale pour P0.1.4/P0.1.5. Le filtre par
socket est optionnel et ne s'active que si l'ancre cible en porte un.

## 4. Matrice de compatibilité (expérimentée et testée)

| Assemblage | Statut | Règle / ancres | Remarque |
| --- | --- | --- | --- |
| Pente 26°/45° sur dessus de mur / porte / fenêtre | Autorisé | `wall_support` → `top_center`, tangente du mur | Égout au centre du mur, montée vers l'intérieur ; dessous de collision sur le dessus du mur |
| Pente sur poteau | Autorisé | `wall_support` → `top` | Aucun mur ni ferme obligatoire ; testé à 45° |
| Pente sur poutre | Autorisé | `wall_support` → `top_center` de poutre | Même donnée +2,50 m que le mur |
| Pente opposée sur pente | Autorisé | `ridge_join` → `ridge_join`, socket `ridge` | Rotation 180° autour de Y, faîtage confondu à 2,00 m de portée |
| Faîtière sur faîtage de pente | Autorisé | base faîtière → `ridge_cap` | Centrée sur la ligne de faîtage ; apex au-dessus des deux pentes |
| Faîtière bout à bout | Autorisé | `end_a/end_b` → `end_b/end_a`, socket `cap_end` | Modules de 2,00 m |
| Débord sur égout de pente | Autorisé | `attach_eave` → `eave_join`, socket `eave` | Continue la face supérieure 0,60 m vers l'extérieur et descend de `0,60 × tan(pitch)` |
| Pente côte à côte (largeur d'égout) | Autorisé | `side_px/nx` → `side_nx/px`, socket `side` | Translation 2,00 m (ou 1,00 m demi-largeur), arasement à l'axe |
| Pignon sur arête de deux modules de mur | Autorisé | base pignon → `gable_join_b` (mur 1) ou `gable_join_a` (mur 2) | Centre le pignon 4,00 m sur l'arête partagée ; le pignon ne se pose pas sur `top_center` |
| Chevron incliné sur poteau / mur / poutre | Autorisé | `wall_support` → `top_center` / `top` | Même repère de pente que la toiture, section 0,12 × 0,18 m |
| Poutre faîtière sur poteau / mur / poutre | Autorisé | base → `top_center` / `top` | Section 0,22 × 0,22 m, longueur 2,00 m |
| Poutre faîtière bout à bout | Autorisé | `end_a/end_b` → `end_b/end_a` | Modules de 2,00 m |
| Pente pignon contre pente (rive de pignon) | Tolérée avec joint borné | Règle `_joint_overlap_allowed` dédiée `roof_gable`/`roof_slope` | Demi-épaisseur du mur de pignon sous la rive, bande ≤ 0,16 m, volume ≤ 0,60 m³ |
| Chevauchements de toiture hors joint | Refusés | Requêtes convexes + tolérances bornées (bande ≤ 0,12 m, volume ≤ 0,08 m³) | Pas de désactivation globale des collisions |
| Démontage ciblé d'une pente | Autorisé | `try_dismantle(uid)` | Laisse l'autre pente, la faîtière et les débords en place |
| Combles accessibles | Sans plafond de toiture | Les profils toiture ne génèrent aucune dalle de plafond ; plancher/trémie/escalier restent les profils existants | Aucune ferme obligatoire ; zone E deux niveaux + escalier + `floor_opening` |
| Construction libre | Autorisée sous validation profil/collision | Profils toiture `ground_allowed = false` mais posables sur supports et en mode libre sur pièce | Pas de truss imposé |
| Mélange de portées différentes sur un même faîtage/rive | Non filtré par le solveur générique | Le contrat demande d'apparier mêmes portées/largeurs | Limite documentée ; recette/revue utilisent des modules homogènes |
| Noue / arêtier / lucarne | Non couvert | Aucun profil vallée/hip/dormer | Maison en L : deux volumes orthogonaux dont les pentes se croisent au coin ; `known_limits` du contrat |

Règles de collision : pente/débord/chevron = prisme convexe à 8 points épousant
la face supérieure et des coupes verticales (épaisseur verticale
`0,12 / cos(pitch)`, chevron `0,18 / cos(pitch)`) ; pignon = prisme triangulaire
6 points (0,14 m) ; faîtière = deux prismes (un par bras) ; poutre faîtière =
boîte. Les visuels provisoires suivent la même face supérieure ; le pignon est
un maillage triangulaire teinté bois clair (provisoire, sans planches
individuelles).

## 5. Scène de revue P0.1.6 (`construction_recette_p016.tscn`)

121 pièces au total, dont **37 pièces de toiture**, **6 labels** lisibles,
zone libre vide. Départ en **caméra libre** au-dessus de la scène (`V` pour le
joueur FPS, spawn dans la zone libre).

| Zone | Label | Contenu | Intention de revue |
| --- | --- | --- | --- |
| **A** | Cabane monopente 26° (débord de toit) | 2×2 m : fondation, plancher, 4 murs ; 1 pente 26°, 1 débord avant, 1 poutre faîtière sous la pente haute, 2 poteaux hauts | Pente unique 26°, débord 0,60 m, appui de la pente haute par poutre faîtière/poteaux |
| **B** | Cabane deux pentes 26° (faîtière, pignons) | 2×4 m : 2 fondations, 2 planchers, porte + 5 murs ; 2 pentes 26°, 1 faîtière, 2 débords (avant/arrière), 2 pignons | Gable complet 26°, jonction faîtage, faîtière, débords des deux égouts, pignons |
| **C** | Maison en L (volumes orthogonaux, coins) | 3 travées en L : 3 fondations, 3 planchers, 1 porte + 7 murs ; 4 pentes 26° en deux volumes orthogonaux, 2 faîtières, 2 pignons extérieurs | Emprise en L, deux faîtages orthogonaux, coins ; **limite** : pas de pièce de noue, les pentes se croisent au coin |
| **D** | Abri sur poteaux 45° (sans mur, chevrons) | 2×4 m : 2 fondations, 2 planchers, 4 poteaux, 6 poutres ; 2 pentes 45°, 1 faîtière, 4 chevrons inclinés exposés sous la toiture, 1 poutre faîtière sous le faîtage | Toiture 45° sur poteaux/poutres sans mur ni ferme, chevrons inclinés |
| **E** | Combles accessibles 26° (escalier + trémie) | 6×4 m sur deux niveaux : 6 fondations, 10 planchers, 1 porte + 19 murs, escalier + `floor_opening` ; 6 pentes 26° (3 modules par versant), 3 faîtières, 2 pignons | Deux niveaux, accès aux combles par escalier + trémie, 3 modules de pente côte à côte, pignons 4 m, aucun plafond bloquant |
| **F** | Zone libre (assemblage au choix) | Aucune pièce préconstruite | Tester le radial « Toits », les modes, l'ordre de pose et le démontage |

Les explications d'appui de la zone A (poteaux hauts traversant le mur arrière)
et le croisement des deux volumes de la zone C sont des choix de mise en scène
provisoires de la recette, pas des règles du contrat.

## 6. Tests et résultats

Commandes exécutées dans le worktree P0.1.6 (Godot 4.7.2, projet
`prototypes/fps-sandbox`) :

```powershell
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_p016_test.gd
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_p015_test.gd
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_p014_test.gd
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_p013_test.gd
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_p012_test.gd
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_p011_test.gd
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_lab_test.gd
& $godot --path $proj --script res://tests/construction_p016_render_test.gd -- --outdir=<dossier absolu>
```

Résultats observés :

- `construction_p016_test.gd` : **81 passés, 0 échec** — chargement 28 profils,
  contrat V2 P0.1.5 inchangé (13 profils, `roof_future`, pas de rôles toiture
  acceptés), addendum versionné, formules 26°/45° et portées/demi-portées/
  débords, rôles/catégorie `roofs`/`ground_allowed=false`, dessus murs/poteaux/
  poutres étendus + `gable_join_a/b`, colliders convexes et AABB visuels,
  radial 7 secteurs pour V1 / 8 secteurs « Toits » 15 pièces pour V2, pente sur
  mur, seconde pente sur faîtage (180° à l'endroit, faîtage confondu), faîtière,
  débord avant et débord sur pente opposée, extension latérale, démontage ciblé,
  pente 45° sur poteau, pente sur poutre, chevron sur poteau, poutre faîtière
  sur poteau + extension bout à bout, pignon sur arête de murs, ordre de pose
  indépendant (deux pentes + faîtière + débords), scène 121 pièces / 6 labels /
  zone libre vide / 37 corps toiture / radial 8 catégories, FPS et HUD hérités.
- Rendu réel non-headless `construction_p016_render_test.gd` : **16 passés,
  0 échec** (8 captures PNG non vides vérifiées + 8 vérifications de fichiers).
- Régressions avec `--fixed-fps 60` : `construction_lab_test` **67/0**,
  `construction_p011_test` **104/0**, `construction_p012_test` **99/0**,
  `construction_p013_test` **86/0**, `construction_p014_test` **70/0**,
  `construction_p015_test` **80/0**. Sans `--fixed-fps 60`, deux tests
  préexistants P0.1.1/P0.1.2 échouent aussi sur la base `cef369c` ; ils
  repassent avec l'option utilisée par les suites P0.1.5.
- Les tests P0.1.4/P0.1.5 ne chargent jamais le JSON toiture ; le catalogue,
  le radial et le solveur restent rétrocompatibles (7 catégories, sélection par
  normale sans socket).

## 7. Captures réelles

Dossier `docs/construction-p016-captures/` (générées par
`construction_p016_render_test.gd`) :

- `p016_overview.png` — vue d'ensemble des six zones ;
- `p016_monopitch_26.png` — cabane A monopente 26° + débord ;
- `p016_two_pane_26.png` — cabane B deux pentes 26° + faîtière + pignons ;
- `p016_l_house.png` — maison C en L, volumes orthogonaux et coins ;
- `p016_shelter_45.png` — abri D sur poteaux 45° + chevrons ;
- `p016_attic_exterior.png` — zone E, combles accessibles vu extérieur ;
- `p016_attic_west_gable.png` — zone E, pignon ouest + porte d'accès ;
- `p016_radial_toits.png` — HUD + radial « Toits » 1/15 sélectionnant
  « Pente 2 m — 26° ».

## 8. Recette humaine courte (revue de Scott, laissée ouverte)

1. **Vue d'ensemble** : la scène s'ouvre en caméra libre au-dessus des six
   labels A–F. Repérer A monopente, B deux pentes, C L, D abri poteaux, E
   combles, F zone libre.
2. **A — monopente 26°** : tourner autour de la cabane ; vérifier la pente
   unique, le débord de 0,60 m qui prolonge l'égout, l'appui de la pente haute
   sur la poutre faîtière/poteaux et l'absence de trou visible au joint d'égout.
3. **B — deux pentes 26°** : vérifier le faîtage (deux pentes à l'endroit,
   faîtière centrée), les pignons qui ferment le triangle sous les pentes, les
   débords avant/arrière et la porte.
4. **C — maison en L** : vérifier l'emprise en L, les deux volumes de toiture
   orthogonaux, les pignons extérieurs et les coins. Noter explicitement le
   croisement des pentes au coin intérieur : **aucune pièce de noue** n'existe
   encore, c'est une limite assumée.
5. **D — abri 45°** : vérifier la pente 45° plus raide, l'absence de mur, les
   quatre poteaux + poutres, les chevrons inclinés visibles sous la toiture et
   l'absence de ferme obligatoire.
6. **E — combles accessibles** : observer l'extérieur deux niveaux, le pignon
   ouest et la porte ; entrer si souhaité (`T` puis `V` pour le joueur FPS) et
   vérifier l'escalier + trémie, l'absence de dalle de plafond sous la toiture
   et la continuité des trois modules de pente par versant.
7. **Radial « Toits »** : appuyer sur `B` ; vérifier le 8ᵉ secteur « Toits »
   avec 15 pièces, faire défiler à la molette (pente 26/45, demi-largeur,
   demi-portée, débord, faîtière, pignon, chevron, poutre faîtière) et choisir
   une pièce ; vérifier que le HUD l'affiche.
8. **Accrochage sur mur** : en zone libre F, poser fondation + plancher + mur,
   choisir `roof_slope_2m_26` dans le radial, viser le dessus du mur : la
   prévisualisation doit s'accrocher à l'égout, monter vers l'intérieur, et le
   clic gauche poser la pente.
9. **Accrochage sur poteau / poutre** : poser un poteau et/ou une poutre,
   viser leur dessus : la pente, le chevron ou la poutre faîtière doit s'y
   accrocher sans ferme ni mur.
10. **Deuxième pente, faîtière, débord, rive** : viser l'ancre de faîtage de
    la première pente pour poser la pente opposée (elle doit pivoter à
    l'endroit) ; poser la faîtière sur le faîtage, un débord sur l'égout, une
    pente côte à côte sur la rive latérale ; vérifier l'absence de refus
    injustifié et la propreté des joints.
11. **Pignon** : sur deux modules de mur latéraux, viser leur arête haute
    partagée et poser `roof_gable_4m_26` ; vérifier que le pignon se centre sur
    les deux modules et ferme le triangle.
12. **Ordre, démontage, F3** : construire le même ensemble de toiture dans un
    ordre différent (pente arrière d'abord, puis l'autre pente et la faîtière) ;
    vérifier que les pièces convergent aux mêmes positions ; démonter une
    pente au clic droit et vérifier que le reste demeure ; activer `F3` pour
    inspecter ancres/pivots/collisions.
13. **Verdict humain** : Scott/Erwan tranchent — adopter/ajuster le contrat
    toiture (`2.0.0-roof-proposal`), ou le refuser. **Aucun changement du
    contrat partagé, aucun asset B.2/B.3, aucun merge ni push avant ce verdict.**

## 9. Limites connues et retour arrière

- **Aucune validation humaine P0.1.6** : contrat `proposed_experimental`, aucun
  commit de code, aucun push/merge, assets provisoires uniquement.
- **Pas de noue, arêtier, hip, lucarne** : la maison en L utilise deux volumes
  orthogonaux qui se croisent au coin ; une vraie noue modulaire reste à
  concevoir avant un usage L propre.
- **Pas d'intégrité structurelle avancée** : ni charge, ni vent, ni neige, ni
  propagation de support ; pente et pièces reposent sur la validation
  d'ancrage/collision existante.
- **Mélange de portées non rejeté** par le solveur générique : l'utilisateur et
  la recette doivent apparier mêmes portées/largeurs aux sockets de faîtage/rive.
- **Visuels provisoires** : dalles bois inclinées, faîtière en deux bras, pignon
  triangulaire teinté clair, chevrons/poutres en boîtes ou bois existant ;
  aucune production d'art finale, aucun impact B.2.
- **Pente haute de la zone A** : mise en scène de revue par poteaux hauts
  traversant le mur arrière, pas une solution structurelle validée.
- **Retour arrière** : tous les ajouts P0.1.6 sont soit des nouveaux fichiers
  (`construction_profiles_axis_v2_roof.json`, `construction_world_p016.gd`,
  `construction_lab_p016.gd`, `construction_recipe_p016.gd`,
  `construction_recette_p016.tscn`, tests/rendu P0.1.6, docs), soit des
  crochets rétrocompatibles ciblés dans le catalogue, le radial, le solveur,
  la factory et `ALL_CATEGORIES`. Le worktree P0.1.5 `cef369c` et le worktree
  P0.1.4 `7f4997b` restent intacts ; il suffit de ne pas merger la branche
  `exp/construction-p016` pour tout annuler.

## 10. Coordination Asset Factory et statut des affirmations

- **B.1/B.2** : aucun fichier Asset Factory B.1 ni B.2 modifié, les travaux
  B.2 en cours ne sont ni interrompus ni modifiés par P0.1.6, aucun produit
  B.2 n'a été touché, aucun asset définitif. Le contrat toiture est
  **provisoire** et prépare seulement une future entrée **B.3** complémentaire
  des pièces B.2 existantes, si la revue humaine l'accepte :
  dimensions/angles 26°/45°, portée 2,00 m, largeurs 2,00/1,00 m, demi-portée
  1,00 m, débord 0,60 m, pivots et sockets listés au §3, collisions convexes
  séparées, préfixe d'ancres `anchor_`, cordages/cordes/chevilles en GLB ou
  slots séparés, LOD/compression/anti-répétition à définir. Aucune génération
  d'asset B.3, aucune modification de la production B.2 en cours.
- **Statut des affirmations** : les tests P0.1.6 sont des vérifications
  exécutées dans le prototype Ostravon, pas des observations de jeu. Les choix
  de portée 2,00 m, `rise = run × tan`, sockets, collisions convexes et filtre
  par socket sont des **propositions d'ingénierie** documentées et testées
  localement ; aucune hypothèse de toiture n'est présentée comme une
  observation de jeu confirmée.
