# Construction Lab — P0.1

Laboratoire autonome pour expérimenter les fondations de construction sans
toucher First Playable, le menu principal, `dev` ou le serveur DEV. Aucun asset
définitif n'est produit : les pièces utilisent une géométrie provisoire et le
seul modèle réutilisé est l'établi primitif existant.

## Lancement

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  res://labs/construction_lab/construction_lab.tscn
```

Ou ouvrir `labs/construction_lab/construction_lab.tscn` dans Godot 4.7.2 et
lancer **F6**.

## Commandes

| Entrée | Action |
| --- | --- |
| Souris | viser (capture au clic gauche, libération avec Échap) |
| ZQSD / WASD (flèches) | vol horizontal |
| Espace / E, Ctrl / C | monter, descendre |
| Maj | vitesse accélérée |
| 1 à 6 | sélectionner Fondation, Poteau, Poutre horizontale, Plancher, Mur, Établi |
| R / Maj+R / molette | rotation par pas de 90° autour du point d'accrochage |
| Clic gauche | poser la pièce sélectionnée si le placement est valide |
| Clic droit | démonter la pièce visée |

L'aperçu translucide est **vert** quand le placement est valide et **rouge**
quand il est refusé ; le motif est affiché en bas du panneau (collision, surface
non supportée, aucun point d'accrochage compatible, hors de portée, etc.).

## Recette humaine proposée

1. **Sol** : sélectionner `1` Fondation, viser le sol plat et clic gauche.
   La fondation apparaît.
2. **Refus** : sélectionner `3` Poutre puis viser le sol : l'aperçu est rouge
   (« surface non supportée »), le clic gauche ne crée rien. Sélectionner `4`
   Plancher ou `5` Mur sur le sol : même refus.
3. **Accrochage** : sélectionner `2` Poteau et viser un coin du dessus de la
   fondation (les quatre coins sont des points d'accrochage configurables).
   Poser deux poteaux sur deux coins.
4. **Poutre** : sélectionner `3` Poutre, viser le côté d'un poteau (hauteur
   ~1,9 m) ou son sommet : la poutre s'aligne sur le point d'accrochage.
5. **Rotation** : avant de poser, appuyer sur `R` ou la molette : la pièce
   pivote de 90° par pas discrets (par exemple une poutre sur le sommet d'un
   poteau change d'axe).
6. **Enchaînement** : viser le centre du dessus de la fondation avec `4`
   Plancher, poser ; puis viser le centre du plancher avec `5` Mur, poser.
   Un plancher peut aussi s'étendre sur le côté d'un autre plancher. Viser le
   dessus d'un plancher permet de poser poteau, mur ou établi.
7. **Collision** : viser le sol juste à gauche ou à droite d'une pièce déjà
   posée avec une pièce plus large, ou viser le sol devant un bloc obstacle
   (`ObstacleA` / `ObstacleB`) : l'aperçu devient rouge (« collision ») et le
   clic gauche ne crée rien.
8. **Établi** : sélectionner `6` Établi, viser le sol plat : il se pose avec
   son modèle GLB existant, ou sur le dessus d'une fondation / d'un plancher.
9. **Démontage** : clic droit sur une pièce posée : elle disparaît et le
   compteur « Pièces posées » diminue. Un second clic droit au même endroit ne
   retire rien de plus.

## Profils P0.1

Les profils sont dans `systems/construction/construction_profiles.json`.
Origine au centre de la base (`bottom_center`), unités en mètres.

| Profil | Rôle | Dimensions (m) | Ancres configurées |
| --- | --- | --- | --- |
| `foundation` | foundation | 2,00 × 0,30 × 2,00 | `top_center` (plancher, mur, établi), `post_nw/ne/sw/se` (poteau) |
| `post` | post | 0,22 × 2,40 × 0,22 | `base`, `top`, `side_px/nx/pz/nz` (poutre) |
| `beam` | beam | 2,00 × 0,22 × 0,22 | `end_a`, `end_b`, `bottom_center` (poteau) |
| `floor` | floor | 1,48 × 0,14 × 1,48 | `base`, `top_center`, `side_px/nx/pz/nz` |
| `wall` | wall | 1,48 × 2,20 × 0,14 | `base` |
| `workbench` | workbench | 1,40 × 0,85 × 0,70 | `base` — modèle `ostravon-workbench-primitive-v01.glb` |

Chaque ancre déclare une `position` locale, une `normale` sortante et la liste
`accepts` des rôles admis. Les réglages `max_snap_distance_m` (1,4 m),
`rotation_step_degrees` (90°) et `max_reach_m` (7 m) sont dans le même document.

## Extensions déclarées, non implémentées en P0.1

Le document et l'état portent déjà les champs nécessaires aux lots suivants,
sans aucun comportement associé :

- `requirements` (liste `item_id` / `quantity`) et `build_seconds` par profil :
  consommation des ressources et construction progressive à brancher plus tard
  via l'inventaire et le crafting existants ;
- `health_max` par profil et `health` par pièce : intégrité structurelle future ;
- `uid` monotone alloué par `ConstructionState`, `revision`, `state` et
  `length_scale` par pièce : base d'un futur document persistant et d'une
  autorité serveur (commandes validées côté autorité, un seul vocabulaire avec
  `ArenaNetworkSession` / `PhysicalTimber`).

Ne sont volontairement **pas** implémentés : consommation d'inventaire, établi
fonctionnel, construction progressive, graphe d'appuis / effondrement,
sauvegarde, réseau, portage, collisions entre joueurs et pièces, génération
d'assets.
