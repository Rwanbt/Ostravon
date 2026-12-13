# Contrats d'import — assets de survie primitive

État : les packs **Primitive Survival V0.1**, **Woody Bush V0.2** et
**Primitive Survival V0.2** sont livrés et intégrés dans la boucle First
Playable V0.3. Ce document conserve les contrats d'import et consigne les
décisions prises à l'intégration. Aucun fichier source de l'Asset Factory n'est
modifié par le jeu.

## Intégration V0.3 — fichiers livrés

Copiés dans `assets/objects/` et `assets/ui/inventory/` :

| Identifiant | Modèle | Icône | Usage |
|---|---|---|---|
| `primitive_branch` | `ostravon-branch-dead-v01.glb` | oui | branche ramassable, production des buissons |
| `primitive_fiber` | `ostravon-fiber-bundle-v01.glb` | oui | faisceau de fibres dans le sac |
| — | `ostravon-fiber-plant-v01.glb` | — | plante à fibres du monde |
| `primitive_rope` | `ostravon-rope-v01.glb` | oui | corde |
| `primitive_axe` | `ostravon-axe-primitive-v01.glb` | oui | hache équipée |
| `primitive_pickaxe` | `ostravon-pickaxe-primitive-v01.glb` | oui | pioche équipée |
| — | `ostravon-bush-woody-v02{,-partial,-exhausted}.glb` | — | les trois états du buisson |
| `primitive_bench` | `ostravon-workbench-primitive-v01.glb` | oui | établi (placement en C.2) |
| `primitive_bow` | `ostravon-bow-primitive-v01.glb` | oui | arc (tir en lot D) |
| `primitive_arrow` | `ostravon-arrow-primitive-v01.glb` | oui | flèche |
| — | `ostravon-arrow-primitive-bundle-v01.glb` | — | pile visuelle pour une pile de 5 flèches ou plus |

Décisions mesurées :

- **Hache primitive** : hauteur livrée 0,593911 m, contrat de gameplay 0,72 m.
  L'échelle `0.72 / 0.593911` est appliquée par `ItemModels.scale_for()` au
  chargement, jamais dans le GLB. La vue en main et la chute utilisent la même
  échelle.
- **Branche** : axe long livré sur `+X`, pas `+Y`. Le modèle est posé tel quel
  dans le monde ; la coque convexe est générée depuis le maillage, à l'échelle
  1,0 (pas l'agrandissement 1,8 des éclats miniers).
- **Plante à fibres** : pivot au pied, touffe 0,79 × 0,75 × 0,70 m, dans la
  sphère de collecte existante (rayon 0,5 m à 0,42 m).
- **Buisson** : pivot au sol, 1,15 × 0,95 × 0,90 m à l'état intact. Les groupes
  `Harvest_A`, `Harvest_B` et `Harvest_C` sont des nœuds distincts. Le passage
  intact → partiel retire B et C, le passage partiel → épuisé retire A. Une
  seule coque cylindrique stable (rayon 0,55 m, hauteur 0,95 m) sert les trois
  états : aucune collision résiduelle, aucun déplacement.
- **Arc** : `BowBody` et `BowString` conservent une clé de forme nommée
  `Tension` après import ; `GripWrap` reste rigide. Vérifié par
  `tests/primitive_asset_integration_test.gd`.
- **Flèche** : pivot à l'encoche, axe long vers `-Z`, 0,71 m. La pile visuelle
  n'est pas un objet de catalogue séparé.
- **Établi** : empreinte 1,40 × 0,85 × 0,70 m (X/Y/Z), pivot au centre de
  l'empreinte, repère `placement_centre`. Aucun placement n'est encore codé.

Les dimensions existantes sont mesurées, pas estimées :

```bash
godot --headless --path . --script res://tools/measure_primitive_assets.gd
```

| Modèle existant | Taille mesurée (m) | Centre | Réutilisation |
|---|---|---|---|
| `assets/objects/lab_stone.glb` | 0,146 × 0,095 × 0,148 | (-0,002 ; 0,047 ; 0,038) | **Oui** : petite pierre libre et pierre détachée |
| `assets/objects/lab_axe.glb` | 0,249 × 0,720 × 0,065 | (-0,016 ; 0,230 ; 0,001) | Référence de pivot et d'échelle pour la hache primitive |
| `assets/objects/lab_pickaxe.glb` | 0,384 × 0,820 × 0,078 | (-0,046 ; 0,262 ; 0,002) | Référence pour la pioche primitive |
| `assets/objects/lab_wood.glb` | 0,368 × 0,180 × 0,232 | (-0,109 ; 0,090 ; 0,020) | Référence de volume pour une branche |

## Règles communes

- Unité Godot : 1 unité = 1 mètre. Échelle du nœud racine : `1, 1, 1`.
- Format : GLB, Y vers le haut, face avant vers `-Z`.
- Pivot : à l'origine du fichier, au point de prise en main ou au point de pose
  décrit ci-dessous. Ne jamais compenser un pivot décalé par un `position` dans
  `item_models.gd`.
- Collision : une seule coque convexe propre par objet ramassable. Elle est
  générée par le jeu (`Mesh.create_convex_shape()` dans
  `systems/inventory/physical_resource_body.gd`), donc le maillage doit rester
  convexe ou quasi convexe, sans trou ni face retournée. Budget indicatif :
  ≤ 500 triangles par objet de récolte.
- Matériaux : 1 à 2 matériaux PBR par objet, albédo ≤ 2048 × 2048, rugosité et
  métallicité dans la plage réaliste. Pas d'émission, pas de transparence hors
  fibres. Les objets doivent rester lisibles sous l'éclairage extérieur du World
  Lab sans matériau dédié.
- Icône : PNG 128 × 96 à fond transparent, cadrage identique aux icônes
  existantes, placé dans `assets/ui/inventory/<id>.png`. Le nom de fichier suit
  l'identifiant du catalogue (`systems/inventory/lab_items.json`). Sans PNG, le
  jeu garde la silhouette vectorielle de `ui/inventory/inventory_icon.gd`.
- Identifiants catalogue concernés : `primitive_branch`, `primitive_fiber`,
  `primitive_rope`, `primitive_axe`, `primitive_pickaxe`, `lab_stone`.

## 1. Branche — `primitive_branch`

| Champ | Contrat |
|---|---|
| Rôle | Objet physique qui tombe du tronc puis se ramasse avec **E** |
| Dimensions | Longueur 0,70 à 0,90 m ; diamètre 0,04 à 0,07 m ; encombrement ≤ 0,95 m |
| Pivot | À l'extrémité la plus épaisse, axe long sur **+Y** |
| Collision | Coque convexe du bois seul ; pas de feuilles ni de brindilles détachées |
| Prise en main | 30 % de la longueur depuis le pivot (comme `GRIP_RAISE` de `tool_view.gd`) |
| Matériaux | Écorce brun-gris rugueuse, bois clair sur les cassures |
| Icône | Branche isolée, orientée diagonalement, 128 × 96 |
| Remplace | Le cube de secours de `physical_resource_body.gd` (0,43 m) |

## 2. Fibres végétales au sol — `primitive_fiber` (bosquet)

| Champ | Contrat |
|---|---|
| Rôle | Bosquet cueilli avec **E**, visible et épuisable, réapparition après 20 s |
| Dimensions | Touffe de 0,55 à 0,75 m de haut, 0,7 à 0,9 m de large |
| Pivot | Au pied de la touffe, sur le sol |
| Collision | Sphère existante (`Forage`), rayon 0,5 m centrée à 0,42 m : le modèle doit tenir dans ce volume |
| Matériaux | Vert prairie, feuilles fines, alpha découpé autorisé |
| Icône | Non requis pour le bosquet (pas d'objet de catalogue) |
| Remplace | Les trois `SphereMesh` vertes de `systems/primitive/forage_node.gd` |

## 3. Fibres récoltées — `primitive_fiber` (objet)

| Champ | Contrat |
|---|---|
| Rôle | Objet de sac, 40 g, pile de 30 |
| Dimensions | Faisceau de 0,22 à 0,28 m, 0,10 m de diamètre |
| Pivot | Au lien du faisceau, axe long sur **+Y** |
| Collision | Aucune (objet de sac uniquement) ; le modèle ne sert qu'à l'icône et à l'aperçu |
| Matériaux | Fibres vert pâle à beige, quelques fibres libres |
| Icône | Faisceau vertical lié, 128 × 96 |
| Remplace | La silhouette vectorielle actuelle |

## 4. Corde — `primitive_rope`

| Champ | Contrat |
|---|---|
| Rôle | Objet de sac, 150 g, pile de 10, ingrédient de la hache, de la pioche, de l'établi |
| Dimensions | Couronne de 0,28 à 0,32 m de diamètre, 0,08 m d'épaisseur |
| Pivot | Au centre de la couronne |
| Collision | Aucune (objet de sac) |
| Matériaux | Fibres tressées beige-brun, rugosité élevée |
| Icône | Couronne vue de trois quarts, 128 × 96 |
| Remplace | La silhouette vectorielle actuelle |

## 5. Hache primitive — `primitive_axe`

| Champ | Contrat |
|---|---|
| Rôle | Outil équipé, 1 000 g, abat les arbres via `PhysicalTimber.is_axe()` |
| Dimensions | Longueur 0,68 à 0,76 m ; tête 0,14 à 0,20 m de large |
| Pivot | Au bas du manche, manche sur **+Y**, tranchant vers **-X** (référence : `AXE_EDGE` = (-0,122 ; 0,51 ; 0) dans `tool_view.gd`) |
| Collision | Aucune (outil en main) ; collision de récolte portée par l'arbre |
| Prise en main | Main droite, 18 % de la hauteur du manche (comme la hache de laboratoire) |
| Matériaux | Manche bois, tête pierre taillée avec lien de corde |
| Icône | Hache de profil, 128 × 96 |
| Remplace | Le manche cubique + tête `BoxMesh` de `tool_view.gd` |

## 6. Pioche primitive — `primitive_pickaxe`

| Champ | Contrat |
|---|---|
| Rôle | Outil équipé, 1 400 g, récolte minérale |
| Dimensions | Longueur 0,78 à 0,86 m ; tête 0,34 à 0,42 m d'envergure (référence : 0,384 m) |
| Pivot | Au bas du manche, manche sur **+Y**, pointe sur **-X** |
| Collision | Aucune (outil en main) |
| Prise en main | Main droite, 18 % de la hauteur du manche |
| Matériaux | Manche bois, tête pierre, lien de corde |
| Icône | Pioche de profil, 128 × 96 |
| Remplace | Le manche cubique + tête `BoxMesh` de `tool_view.gd` |

## 7. Petites pierres — `lab_stone`

Réutilisation **validée** : `lab_stone.glb` mesure 14,6 × 9,5 × 14,8 cm, un seul
maillage, pivot bas et coque convexe. C'est une pierre libre crédible pour un
objet de 1 000 g. Aucun nouvel asset n'est nécessaire pour les pierres libres ni
pour les éclats minés. Une variante de teinte (2 à 3 matériaux) suffirait si la
répétition devenait visible.

## État de production

Les six contrats ci-dessus sont couverts par les packs livrés, à l'exception des
variantes de teinte des pierres (non nécessaires au prototype). Les icônes sont
des PNG 512 × 512 rendues par l'Asset Factory ; le jeu les redimensionne dans la
grille et le panneau de fabrication.

Chaque livraison se valide sans modification de code : déposer le GLB au chemin
attendu par `systems/inventory/item_models.gd` (ou l'ajouter à `PATH_BY_ID`), et
l'icône dans `assets/ui/inventory/`. Le jeu dégrade proprement en l'absence de
fichier.
