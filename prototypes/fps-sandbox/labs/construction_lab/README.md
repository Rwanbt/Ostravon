# Construction Lab — P0.1.2

Laboratoire autonome pour expérimenter l'assemblage modulaire, l'accrochage
direct par bords/extrémités, la construction à deux niveaux, les ouvertures,
l'escalier provisoire et le menu radial de construction. Aucun changement n'est
apporté à First Playable, au menu principal, à `dev`, au serveur DEV ou à #91.
Les comportements validés en P0.1.1 restent couverts par leurs suites de tests.
Le travail P0.2-A1 reste suspendu dans `stash@{0}` et n'est pas réappliqué :
aucune consommation de ressources, aucun inventaire, aucune transaction.

## Lancement

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  res://labs/construction_lab/construction_lab.tscn
```

Scène de recette dédiée :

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
| `B` | ouvrir / fermer le menu radial de construction |
| `M` | cycler Accrochage intelligent → Grille magnétique → Placement libre |
| `Tab` / `Maj+Tab` | choisir une autre ancre compatible lorsque plusieurs sont proches |
| `1` à `9` | raccourcis P0.1.1 conservés : Fondation, Plancher, Petit plancher, Mur, Demi-mur, Poteau, Poutre 1 m, Poutre 2 m, Établi |
| `R` / `Maj+R` / molette | rotation par pas du mode courant (90° modulaire, 22,5° libre) |
| Clic gauche | poser la pièce sélectionnée si le placement est valide |
| Clic droit | démonter la pièce exactement mise en surbrillance |

Dans le menu radial (ouvert avec `B`) : la souris vise une catégorie, la
molette change l'aperçu de pièce dans la catégorie, le clic gauche confirme et
`B`, Échap ou le clic droit ferment sans changer de pièce. Le menu est
volontairement discret : sept quartiers, icônes dessinées, nom de la catégorie
et de la pièce sélectionnée, peu de texte. Le HUD compact n'affiche plus la
liste complète des pièces.

Catégories du menu radial : **Fondations**, **Structure**, **Murs**,
**Ouvertures**, **Planchers**, **Accès**, **Mobilier**.

## Trame et profils P0.1.2

Trame commune : module 2 m, sous-module 1 m, hauteur de mur et de poteau 2,5 m,
origine `bottom_center`, 1 unité Godot = 1 m. Les neuf profils P0.1.1 gardent
leur identifiant, leurs dimensions et leur ordre ; trois profils sont ajoutés.

| Profil | Rôle | Catégorie | Dimensions (L × H × P) | Usage |
| --- | --- | --- | --- | --- |
| `foundation` | foundation | foundations | 2,00 × 0,30 × 2,00 | Plateau 2 × 2 m, juxtaposition par bords |
| `floor` | floor | floors | 2,00 × 0,14 × 2,00 | Plancher, posable au sol sur fondation ou en hauteur sur murs/poutres/poteaux |
| `small_floor` | small_floor | floors | 1,00 × 0,14 × 1,00 | Sous-module 1 × 1 m |
| `wall` | wall | walls | 2,00 × 2,50 × 0,14 | Mur 2 m |
| `half_wall` | half_wall | walls | 1,00 × 2,50 × 0,14 | Demi-largeur 1 m |
| `post` | post | structure | 0,22 × 2,50 × 0,22 | Poteau de coin/intersection, empilement, support de plancher |
| `beam_1m` | beam | structure | 1,00 × 0,22 × 0,22 | Poutre 1 m entre poteaux, support de plancher |
| `beam_2m` | beam | structure | 2,00 × 0,22 × 0,22 | Poutre 2 m entre poteaux, support de plancher |
| `door_frame` | door_frame | openings | 2,00 × 2,50 × 0,14 | Encadrement dans une travée de mur, passage clair 0,90 × 2,10 m |
| `window_wall` | window_wall | openings | 2,00 × 2,50 × 0,14 | Mur à fenêtre, passage clair 1,00 × 1,00 m, allège 0,90 m |
| `stair` | stair | access | 2,00 × 2,50 × 2,00 | Escalier provisoire 10 marches, hauteur 2,50 m, montée vers +Z local |
| `workbench` | workbench | furniture | 1,40 × 0,85 × 0,70 | Établi existant, GLB conservé |

Toutes les pièces construites restent sur le calque de collision `16`
(OST-DEC-012) ; l'aperçu reste sans collider (calque `32`) et non bloquant.

### Ouvertures et escalier

- `door_frame` et `window_wall` utilisent des colliders composites (3 boîtes
  pour la porte, 4 pour la fenêtre) : les dimensions de dégagement sont donc
  logiques et vérifiables, pas seulement visuelles.
- `door_frame` : poteaux latéraux de 0,55 m et linteau de 0,40 m ; ouverture
  claire centrée de 0,90 m de large sur 2,10 m de haut.
- `window_wall` : bande basse 0,90 m, bande haute 0,60 m, piédroits de 0,50 m ;
  fenêtre claire de 1,00 × 1,00 m, allège 0,90 m.
- `stair` : emprise 2 × 2 m, 10 marches de 0,25 m de hauteur et 0,20 m de
  giron, montée vers +Z local. Posé sur un plancher à 0,44 m, son palier haut
  atteint 2,94 m, exactement le dessous du plancher supérieur, au bord de la
  tuile adjacente. Aucun modèle de joueur ni collision joueur n'existe dans le
  lab : la praticabilité réelle des escaliers n'est **pas validée**.

## Accrochage direct par bords et extrémités

Chaque ancre de bord/fin utile déclare un `span` (segment local) en plus de sa
position d'accrochage. Le solveur teste la distance du point visé à ce segment
avec une tolérance de 0,35 m : viser directement le rebord d'un plancher, le
haut d'un mur près de son extrémité ou le bord d'une fondation suffit, sans
devoir viser le centre de la pièce. Les ancres historiques sans `span` gardent
le filtrage par face existant.

Les poteaux aux intersections utilisent les ancres de grille exactes des
fondations/planchers/petits planchers. Si la visée touche un mur ou une pièce
sans ancre de poteau à proximité d'une intersection, le solveur recherche
l'ancre de support sous-jacente (plancher/fondation) et y aligne le poteau :
un poteau visé au bout d'un mur se pose ainsi exactement sur l'intersection de
la trame, sans dérive de 7 cm.

## Construction sur plusieurs niveaux

- Un plancher supérieur se pose sur le sommet d'un mur (`top_center`), d'une
  poutre (`top_center`) ou d'un poteau (`top`), à 2,94 m au-dessus d'un rez-de-
  chaussée posé sur fondation (0,30 m + 0,14 m + 2,50 m).
- Le plancher choisit automatiquement l'ancre de dessous (`support_n/s/e/w`,
  `support_beam_*`, `support_post_*`) et le côté du mur qui aligne son empreinte
  et son orientation sur le plancher existant en dessous. On peut donc viser le
  dessus d'un mur nord ou sud, le plancher se cale sur la bonne tuile.
- Le plancher supérieur a son dessus à 3,08 m ; les murs, encadrements de porte
  et murs à fenêtre s'y posent comme au rez-de-chaussée et poursuivent la
  construction au deuxième niveau, voire au-delà.
- Les jonctions structurelles (murs, demi-murs, encadrements, murs fenêtre,
  poteaux, poutres) tolèrent un léger recouvrement de joint borné en extents et
  volume. Un chevauchement collinéaire important de deux murs/poutres, un
  poteau enterré dans un support ou un escalier traversant un mur sont refusés.
- Aucun graphe d'appuis, calcul de charge ou effondrement n'est implémenté : il
  s'agit de règles de placement et d'accrochage, pas d'intégrité structurelle
  avancée.

## Kit visuel primitif en bois et assets réutilisés

Le kit visuel est une présentation procédurale simple ; les dimensions
logiques, ancres et collisions restent la seule autorité du profil JSON et ne
sont jamais modifiées pour faire entrer un modèle.

| Asset réutilisé | Origine | Emploi dans le kit |
| --- | --- | --- |
| `assets/environment/construction/ostravon-pine-plank.glb` (planche 2,00 × 0,044 × 0,182 m, 12 triangles, textures intégrées) | copié depuis `Assets-Ostravon/Asset-Factory/productions/harvest-construction-v01/glb/`, validation existante | platelage des fondations et planchers (planches le long de X), parement avant/arrière des murs et demi-murs (planches horizontales empilées, mise à l'échelle visuelle pour couvrir la hauteur 2,5 m) |
| `assets/environment/forestry/ostravon-pine-log.glb` (bûche 2,00 × 0,253 × 0,252 m, 384 triangles, déjà présent dans le projet) | projet FPS Sandbox existant | poteaux (bûche verticale mise à l'échelle 0,22 m × 2,5 m) et poutres 1 m/2 m (bûche horizontale mise à l'échelle, longueur logique exacte) |
| `assets/objects/ostravon-workbench-primitive-v01_Wood_Weathered_Color.jpg` | projet FPS Sandbox existant | matériau bois triplanaire des boîtes procédurales (soubassement de fondation, solives, cadres de porte/fenêtre, escalier) |
| `assets/objects/ostravon-workbench-primitive-v01.glb` | projet FPS Sandbox existant | l'établi conserve son modèle GLB d'origine, non remplacé par le kit |

Aucun nouvel asset généré par IA n'a été produit : la planche est une copie de
l'asset validé déjà existant dans Assets-Ostravon, la bûche et la texture bois
étaient déjà dans le projet, le reste est constitué de `BoxMesh` et
d'instances des deux GLB bois. Godot recrée les textures extraites de la
planche lors de l'import (fichiers `.import` et PNG compagnons versionnés).

## Recette humaine — petite cabane à deux niveaux

Le lab utilise un déplacement en vol ; cette recette vérifie l'assemblage,
les jonctions et les dégagements, pas la marche réelle dans l'escalier.

1. **Lancement** : ouvrir `construction_recette.tscn` (ou `construction_lab.tscn`).
   Vérifier le HUD compact et le réticule. Appuyer sur `B` : le menu radial
   s'ouvre avec 7 catégories et un aperçu de pièce par quartier ; `B`/Échap le
   referme. Tester la molette sur une catégorie puis clic gauche pour choisir.
2. **Fondations et tuile d'escalier** : dans **Fondations**, choisir
   `Fondation`. Poser une fondation au sol, puis quatre autres pour former un
   carré 2 × 2 tuiles (4 × 4 m). Ajouter une **cinquième** fondation accolée au
   nord de l'une des tuiles du carré : c'est la tuile de l'escalier. Viser les
   bords/rebords directement : chaque fondation se juxtapose sans espace.
3. **Planchers** : dans **Planchers**, choisir `Plancher`. Poser un plancher sur
   chacune des cinq fondations (viser le dessus, il se cale sur `top_center`).
   La tuile nord supplémentaire reste sans mur autour : elle accueillera
   l'escalier.
4. **Murs du rez-de-chaussée** : dans **Murs**, choisir `Mur`. Poser les murs
   sur le pourtour du carré de quatre tuiles : 2 au nord, 2 au sud, 2 à
   l'ouest, 2 à l'est (8 murs). Viser le bord du plancher voulu ; les murs
   s'orientent seuls et se rejoignent aux angles. Tester qu'un mur voisin se
   pose en visant l'extrémité haute d'un mur existant (accrochage par le bout).
5. **Porte et fenêtre** : dans **Ouvertures**, choisir `Encadrement de porte`
   et le poser sur le bord nord d'une tuile du carré (à la place d'un mur).
   Choisir `Mur fenêtre` et viser l'extrémité de l'encadrement pour le poser
   côte à côte sur la tuile adjacente. Vérifier l'ouverture claire de porte
   (0,90 × 2,10 m) et de fenêtre (1,00 × 1,00 m, allège 0,90 m) : les cadres
   sont ajourés, pas des caissons pleins. Compléter le pourtour avec les murs
   restants si nécessaire.
6. **Escalier provisoire** : dans **Accès**, choisir `Escalier provisoire` et
   le poser au centre du plancher de la tuile nord supplémentaire. Côté +Z
   local, la dernière marche doit toucher le bord nord du futur plancher
   supérieur ; utiliser `R` (pas de 90°) si l'orientation ne présente pas le
   palier vers la cabane. L'escalier monte de 2,50 m : ses 10 marches sont
   visibles et son palier haut arrive au niveau du dessous du plancher
   supérieur.
7. **Plancher du deuxième niveau** : dans **Planchers**, reprendre `Plancher`.
   Viser le **sommet** d'un mur du pourtour (pas le centre de la pièce) : le
   plancher supérieur se pose à 2,94 m et s'aligne sur la tuile du rez-de-
   chaussée correspondante. Faire les quatre tuiles du carré (viser le mur
   nord pour les tuiles nord, le mur sud pour les tuiles sud). Vérifier que
   les quatre planchers supérieurs sont bord à bord et que l'escalier arrive
   au bord du plancher supérieur de la tuile nord.
8. **Deuxième niveau** : dans **Murs**, poser les murs du pourtour supérieur
   sur les bords des planchers supérieurs (2,5 m au-dessus du plancher, base à
   3,08 m). Sur la tuile nord qui fait face à l'escalier, remplacer le mur
   nord par un `Encadrement de porte` (ouvertures) pour laisser le passage
   depuis le palier de l'escalier ; placer un `Mur fenêtre` sur une autre
   tuile pour vérifier la continuité des ouvertures au deuxième niveau.
9. **Mobilier et vérifications** : dans **Mobilier**, choisir `Établi` et le
   poser sur un plancher libre (le GLB existant est conservé). Tester enfin
   les refus : deux murs collinéaires très superposés ou un poteau enterré au
   milieu d'un plancher doivent être refusés en rouge ; un angle de murs, une
   jonction poutre/poteau et les joints de porte/fenêtre doivent rester verts.
10. **Démontage et modes** : clic droit sur une pièce surlignée pour la
    démonter sans toucher aux autres ; `M` pour vérifier Grille et Libre ;
    `Tab` pour changer d'ancre compatible ; `R`/molette pour la rotation.

## Tests automatisés

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --headless --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  --fixed-fps 60 --script res://tests/construction_p012_test.gd
```

Suites attendues à 0 échec :

- `construction_p012_test.gd` : profils/catégories, kit visuel réutilisé,
  validation des ouvertures, accrochage par bords/extrémités, poteaux aux
  intersections (4 planchers + bout de mur), structure à deux niveaux sur murs,
  poutre et poteau, porte/fenêtre/escalier et dégagements, collisions bornées
  et joints, menu radial et HUD compact ;
- `construction_p011_test.gd` et `construction_lab_test.gd` : non-régression
  P0.1.1 (modes, grille, libre, ancres, rotation, démontage, établi) ;
- régressions ciblées hors construction : `craft_transaction_test`,
  `inventory_v2_test`, `harvest_transaction_test`.

## Limites P0.1.2

- Aucune consommation de ressources, aucun inventaire, aucune transaction :
  P0.2-A1 reste suspendue dans `stash@{0}` et hors de ce lot.
- Aucune toiture (P0.2-A2), aucun établi fonctionnel ni coffre (P0.3), aucun
  graphe d'appuis ou effondrement, aucun portage physique, aucune sauvegarde
  ni réseau.
- Le lab est encore en caméra vol ; aucune collision joueur n'est implémentée.
  La praticabilité réelle de l'escalier, la montée du joueur et le passage
  physique dans la porte/la fenêtre ne sont donc pas validées : seuls les
  dégagements logiques et l'alignement géométrique des colliders composites
  sont testés.
- Les colliders de l'escalier sont des boîtes de marches provisoires ; les
  ouvertures sont des cadres ajourés logiques, sans interaction (porte
  ouvrable, vitrage, verrou) ni navigation.
- Le kit visuel est primitif et provisoire : planches/bûches existantes
  réutilisées et boîtes bois procédurales, sans nouveau asset définitif ni
  optimisation de rendu (instances de planches par mur).
- Les réglages fins d'ergonomie (sensibilité du menu radial, orientation par
  défaut de l'escalier, tolérances de joints) restent à valider par la recette
  humaine.
