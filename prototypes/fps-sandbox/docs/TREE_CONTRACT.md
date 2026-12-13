# Contrat d'arbre `tree-v1`

Un arbre récoltable est décrit par deux GLB et un manifeste, dans
`assets/environment/forestry/`. Ajouter un arbre ne demande aucune modification
de `PhysicalTimber`, `TrunkDamageGrid` ni `TimberSurface` : le code ne connaît
plus aucun chemin d'asset ni aucune dimension.

```text
ostravon-pin-<variante>.manifest.json   ← le contrat
ostravon-pin-<variante>-intact.glb      ← arbre sur pied
ostravon-pin-<variante>-falling.glb     ← fût séparé, sert de référence matière
```

## Frontière de responsabilité

| Le contrat (Asset Factory) | Le jeu (Godot) |
| --- | --- |
| où est le bois, comment le tronc est construit | résistance (`CHOPS_TO_FELL`, capacité de cellule) |
| hauteur, rayon de base, zone de coupe | masse effective (calibrée sur la géométrie) |
| décalage du centre physique en chute | longueurs de grume, trait de scie, souche minimale |
| matières et indices de surface | outil requis, objet récolté, rendement |
| structure du maillage (anneaux, secteurs) | portée, tolérance de visée latérale |

Un champ de gameplay dans le manifeste serait une seconde source de vérité :
il n'y en a aucun.

## Champs

| Champ | Rôle |
| --- | --- |
| `models.standing` | scène instanciée pour l'arbre sur pied |
| `models.falling_reference` | scène lue pour la matière « grain longitudinal » |
| `nodes.standing_trunk` | nom exact du `MeshInstance3D` du tronc |
| `surfaces.bark` / `end_grain` / `long_grain` | indices de surface, plus d'hypothèse positionnelle |
| `geometry.height_m` / `base_radius_m` | calibre de la masse de chute |
| `geometry.chop_zone.top_m` | hauteur frappable, propre à l'arbre |
| `geometry.aim_radius_m` | rayon de visée figé ; absent = mesuré sur le tronc à la hauteur frappée |
| `geometry.hinge_z_m` | hauteur de coupe du producteur (souche / fût) |
| `geometry.crown_start_m` | début de couronne |
| `geometry.fall_body_offset_godot_m` | centre physique du fût en chute, dans le repère Godot |
| `geometry.falling_origin_blender_m` | même valeur en repère Blender, pour la provenance |
| `topology.trunk_rings` / `trunk_sectors` | structure exigée du tronc |

`fall_body_offset_godot_m` est exactement `(x, z, -y)` de
`falling_origin_blender_m`.

## Contraintes de topologie (vérifiées)

`TimberSurface` reconstruit chaque maillage de coupe à partir des sommets de la
**surface 0** du tronc sur pied. Le contrat les rend explicites, et
`TreeContract.validate()` refuse un manifeste qui les contredit :

1. le tronc est un `MeshInstance3D` nommé par `nodes.standing_trunk` ;
2. ses anneaux sont horizontaux et tous au même nombre de secteurs
   (`topology.trunk_rings` et `trunk_sectors`) : 14 × 32 pour les trois pins ;
3. la racine est au pivot sol, sans échelle sur l'instance ;
4. la surface d'écorce est complète (aucune face d'entaille dans la surface 0) ;
5. `hinge_z_m < chop_zone.top_m <= height_m` ; un arbre nouveau arrête sa bande
   de coupe sous `crown_start_m` (le pin historique garde ses 2,4 m).

La chute n'utilise **pas** les GLB `stump`, `notch-*`, `log` : la souche, les
entailles et les grumes sont reconstruits par le jeu. Un arbre n'a donc besoin
que de `intact` et `falling`.

## Ajouter un arbre

1. Générer la variante dans Asset Factory (`harvest-pin-variants-v01` ou le
   profil procédural à venir) ; copier `intact` et `falling` ici.
2. Écrire le manifeste `tree-v1` à partir du manifeste du pack : les valeurs
   `falling_origin_blender_m` et les rayons y figurent déjà.
3. Dans le World Lab de référence, renseigner `tree_contract` sur un emplacement
   `timber` du manifeste V0.2. Les emplacements gardent leur pivot sol et leur
   identifiant de stock propre. Les pins décoratifs restent hors de ce contrat.
4. Lancer `tests/tree_contract_test.gd` : topologie, matériaux, pivot,
   collision, visée, abattage, chute, découpe et indépendance sont contrôlés.
