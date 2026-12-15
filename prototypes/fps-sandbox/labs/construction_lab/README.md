# Construction Lab — P0.1.1

Laboratoire autonome pour expérimenter l'assemblage modulaire, les trois modes
de placement et l'ergonomie de construction sans toucher First Playable, le menu
principal, `dev` ou le serveur DEV. Aucun asset définitif n'est produit : les
pièces utilisent une géométrie provisoire et le seul modèle réutilisé est
l'établi primitif existant. Le commit P0.1 `5a01905` reste la référence
reproductible ; P0.1.1 suspend P0.2-A1 (aucune consommation de ressources).

## Lancement

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  res://labs/construction_lab/construction_lab.tscn
```

Scène de recette dédiée (zones « structure régulière » et « structure libre ») :

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  res://labs/construction_lab/construction_recette.tscn
```

Ou ouvrir l'une des scènes dans Godot 4.7.2 et lancer **F6**.

## Commandes

| Entrée | Action |
| --- | --- |
| Souris | viser (capture au clic gauche, libération avec Échap) |
| ZQSD / WASD (flèches) | vol horizontal |
| Espace / E, Ctrl / C | monter, descendre |
| Maj | vitesse accélérée |
| `M` | cycler Accrochage intelligent → Grille magnétique → Placement libre |
| `Tab` / `Maj+Tab` | choisir une autre ancre compatible lorsque plusieurs sont proches |
| `1` à `9` | Fondation, Plancher, Petit plancher, Mur, Demi-mur, Poteau, Poutre 1 m, Poutre 2 m, Établi |
| `R` / `Maj+R` / molette | rotation par pas du mode courant (90° modulaire, 22,5° libre) |
| Clic gauche | poser la pièce sélectionnée si le placement est valide |
| Clic droit | démonter la pièce exactement mise en surbrillance |

L'aperçu translucide est **vert** quand le placement est valide et **rouge**
quand il est refusé ; le motif est affiché en bas du panneau. Le point
d'accrochage retenu est matérialisé par une petite sphère jaune, le réticule
central est visible, la pièce visée pour le démontage est surlignée en jaune et
la grille magnétique n'apparaît qu'en mode Grille.

## Trame modulaire P0.1.1

Trame commune : module 2 m, sous-module 1 m, hauteur de mur et de poteau 2,5 m.
Origine `bottom_center` pour toutes les pièces, 1 unité Godot = 1 m.

| Profil | Rôle | Dimensions (L × H × P) | Usage |
| --- | --- | --- | --- |
| `foundation` | foundation | 2,00 × 0,30 × 2,00 | Plateau 2 × 2 m, s'assemblage bord à bord par `side_*` |
| `floor` | floor | 2,00 × 0,14 × 2,00 | Recouvrement complet d'une fondation, bords `wall_*` et `sub_*` |
| `small_floor` | small_floor | 1,00 × 0,14 × 1,00 | Sous-module 1 × 1 m, côtés `side_*` et coins poteaux |
| `wall` | wall | 2,00 × 2,50 × 0,14 | Mur 2 m, base sur bord de fondation/plancher, côtés `side_px/nx` |
| `half_wall` | half_wall | 1,00 × 2,50 × 0,14 | Demi-largeur 1 m, s'accroche aux bords et entre murs |
| `post` | post | 0,22 × 2,50 × 0,22 | Coins/intersections 1 m, empilement vertical, ancres poutre `beam_*` |
| `beam_1m` | beam | 1,00 × 0,22 × 0,22 | Poutre nominale 1 m entre deux poteaux espacés de 1 m |
| `beam_2m` | beam | 2,00 × 0,22 × 0,22 | Poutre nominale 2 m entre deux poteaux espacés de 2 m |
| `workbench` | workbench | 1,40 × 0,85 × 0,70 | Établi existant, placement au sol ou sur fondation/plancher |

Toutes les pièces construites sont sur le calque de collision `16`
(OST-DEC-012) ; l'aperçu reste sans collider (calque `32`) et non bloquant.

## Modes de placement

- **Accrochage intelligent** : recherche les ancres compatibles proches de la
  visée (bords, coins, extrémités, intersections), choisit la plus proche avec
  hystérésis pour éviter les oscillations, et permet de changer d'ancre avec
  `Tab` quand plusieurs sont à portée. L'orientation est dérivée de la pièce
  cible (tangente d'ancre) : un mur sur le bord est ou ouest s'aligne
  automatiquement le long de Z.
- **Grille magnétique** : accroche au sol sur une grille locale de 2 m
  (fondation/plancher) ou 1 m (poteau/établi), dont l'origine et l'orientation
  sont dérivées de la fondation ou du plancher existant le plus proche ; grille
  discrète visible uniquement dans ce mode. Les niveaux verticaux restent
  assurés par les ancres des pièces.
- **Placement libre** : aucune aimantation (position exacte au point visé),
  rotation fine par pas de 22,5°, conservation des restrictions de surface et
  des validations de collision.

## Audit P0.1 et corrections P0.1.1

| Symptôme P0.1 | Cause identifiée | Correction P0.1.1 |
| --- | --- | --- |
| Aimantation presque inexistante | Peu d'ancres (5–7 par pièce), distance 1,4 m, pas d'ancres latérales | Ancres modulaires denses (plusieurs par bord/coin), distance 1,6 m, tangentes d'orientation |
| Fondations difficiles à juxtaposer | Aucune ancre latérale de fondation | `side_px/nx/pz/nz` → fondations bord à bord à 2 m exactement |
| Poutres incompatibles avec espacements | Une seule poutre de 2 m, ancres de poteau au sommet uniquement | `beam_1m` et `beam_2m` avec extrémités aux centres de poteaux, ancres `beam_*` à hauteur 2,39 m |
| Murs au milieu des fondations | Ancre `top_center` unique pour mur/plancher/établi | Ancres `wall_*` sur les quatre bords, orientation dérivée du bord |
| Espaces entre murs | Mur large de 1,48 m sans accrochage latéral | Mur 2 m + ancres latérales `side_px/nx`, demi-mur 1 m compatible |
| Planchers trop petits | Plancher 1,48 m sur fondation 2 m | Plancher 2 m = empreinte fondation, petit plancher 1 m |
| Poteaux difficiles à placer | Coins à ±0,86 m sans ancre centrale | Ancres 3 × 3 (coins, milieux, centre), base sur fondation/plancher/petit plancher, empilement `top` |
| Rotation peu satisfaisante | Pas global 90°, orientation non héritée de la cible | Pas par profil (90°) + mode libre 22,5°, orientation héritée de la tangente cible, angle affiché |
| Pas de surbrillance au démontage | Aucun retour de cible | Surbrillance jaune de la pièce visée, démontage de l'uid surligné uniquement, cible affichée dans le HUD |
| Liberté insuffisante | Un seul mode d'accrochage | Trois modes partageant le même solveur : intelligent, grille, libre |

## Recette humaine proposée (P0.1.1)

1. **Lancement** : ouvrir `construction_recette.tscn` ; vérifier le réticule
   central, le HUD compact (mode, rotation, cible, démontage visé) et l'aperçu
   translucide discret.
2. **Mode intelligent — fondations** : sélectionner `1` Fondation, poser une
   fondation au sol. Viser le côté d'une fondation existante et poser : la
   deuxième fondation se juxtapose bord à bord (aucun espace). Recommencer pour
   former un carré de quatre fondations.
3. **Planchers** : sélectionner `2` Plancher, viser le dessus de chaque
   fondation : le plancher recouvre exactement le module. Tester `3` Petit
   plancher sur un quart de plancher (sous-module 1 m).
4. **Murs et angles** : sélectionner `4` Mur, viser chacun des quatre bords
   d'un plancher : le mur s'oriente sur le bord. Viser le côté d'un mur et
   poser (`R` pour tourner de 90°) : deux murs contigus puis un angle droit.
   Sélectionner `5` Demi-mur pour un module de 1 m.
5. **Poteaux** : sélectionner `6` Poteau, viser un coin puis le centre d'une
   fondation/plancher : le poteau s'aligne sur l'intersection ; viser son sommet
   pour l'empiler.
6. **Poutres** : poser deux poteaux espacés de 2 m puis sélectionner `8` Poutre
   2 m, viser le côté d'un poteau : la poutre relie exactement les deux centres.
   Refaire avec deux poteaux espacés de 1 m et `7` Poutre 1 m : aucun
   dépassement ni espace.
7. **Grille magnétique** : appuyer sur `M` jusqu'au mode Grille ; vérifier la
   grille discrète alignée sur la fondation existante, poser une fondation au
   sol sur la grille (2 m) puis un poteau (1 m).
8. **Placement libre** : appuyer sur `M` jusqu'au mode Libre ; vérifier
   l'absence d'aimantation et la rotation par pas de 22,5° (`R`), tout en
   conservant le refus de collision et de surface non supportée.
9. **Ancre multiple** : en mode intelligent, viser le bord d'un plancher avec un
   demi-mur ; utiliser `Tab` pour changer d'ancre compatible et vérifier que le
   point jaune suit l'ancre retenue.
10. **Démontage ciblé** : viser une pièce : elle est surlignée en jaune et le
    HUD affiche « Démontage visé : uid … ». Clic droit : seule cette pièce est
    démontée ; un second clic au même endroit ne retire rien.
11. **Établi (critère validé P0.1)** : sélectionner `9` Établi, le poser au sol
    avec rotation puis sur le dessus d'une fondation ; vérifier que le modèle
    GLB existant est conservé.

## Tests automatisés

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --headless --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  --fixed-fps 60 --script res://tests/construction_p011_test.gd
```

La suite `construction_lab_test.gd` (non-régression P0.1 adaptée aux nouvelles
dimensions) et `construction_p011_test.gd` (assemblages modulaires, modes,
rotation, ancres, surbrillance) doivent toutes deux terminer avec 0 échec.

## Limites P0.1.1

- Aucune consommation de ressources, aucun inventaire, aucune transaction
  (P0.2-A1 suspendue et conservée hors de ce lot).
- Aucune toiture (P0.2-A2), aucun établi fonctionnel ni coffre (P0.3), aucun
  graphe d'appuis ou effondrement, aucun portage physique.
- Aucune sauvegarde, aucun réseau, aucun nouvel asset définitif.
- Les collisions de joint (murs/poteaux/poutres) tolèrent le léger
  recouvrement géométrique nécessaire aux jonctions modulaires ; les
  fondations, planchers, établis et obstacles restent bloquants.
