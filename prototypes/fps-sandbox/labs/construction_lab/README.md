# Construction Lab — P0.1.3

Laboratoire autonome pour expérimenter l'assemblage modulaire, l'accrochage
direct par bords/extrémités, la construction à deux niveaux, les ouvertures,
l'escalier praticable, le menu radial et le contrôleur FPS existant. Aucun
changement n'est apporté à First Playable, au menu principal, à `dev`, au
serveur DEV ou à #91. Les comportements validés en P0.1.1 restent couverts par
leurs suites de tests. Le travail P0.2-A1 reste suspendu dans `stash@{0}` :
aucune consommation de ressources, aucun inventaire, aucune transaction, aucun
réseau, aucune persistance.

## Lancement

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  res://labs/construction_lab/construction_lab.tscn
```

Scène de recette avec la cabane à deux niveaux **préconstruite** (48 pièces :
fondations, planchers, murs, porte, fenêtres, escalier et ouverture de
plancher), jouable directement en FPS :

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  res://labs/construction_lab/construction_recette.tscn
```

Ou ouvrir l'une des scènes dans Godot 4.7.2 et lancer **F6**.

## Commandes

| Entrée | Action |
| --- | --- |
| `V` | basculer **Caméra libre** ↔ **Joueur FPS** (contrôleur existant) |
| ZQSD / WASD | vol en caméra libre ; déplacement du joueur FPS en mode FPS |
| Souris | visée libre en caméra libre ; regard du joueur FPS en mode FPS |
| Espace / Ctrl | monter / descendre en caméra libre ; saut / accroupissement FPS en mode FPS |
| Maj | vitesse accélérée (vol ou sprint FPS) |
| `B` | ouvrir / fermer le menu radial de construction |
| `M` | cycler Accrochage intelligent → Grille magnétique → Placement libre |
| `Tab` / `Maj+Tab` | changer d'ancre compatible lorsque plusieurs sont proches |
| `1` à `9` | raccourcis P0.1.1 conservés : Fondation, Plancher, Petit plancher, Mur, Demi-mur, Poteau, Poutre 1 m, Poutre 2 m, Établi |
| `R` / `Maj+R` / molette | rotation par pas du mode courant (90° modulaire, 22,5° libre) |
| Clic gauche | poser la pièce sélectionnée si le placement est valide |
| Clic droit | démonter la pièce exactement mise en surbrillance |
| Échap | libérer la souris en caméra libre / en mode FPS |

En mode **Joueur FPS**, le contrôleur existant `player/fps_player.tscn` est
utilisé tel quel (aucun second contrôleur) ; son arme de gunplay est désactivée
dans le lab. Le joueur utilise le calque `8` (`PLAYER`) et un masque
`1 | 16` (`WORLD | CONSTRUCTIONS`, valeur 17), ce qui active les collisions
joueur/constructions sur le calque `16` conformément à OST-DEC-012. Les pièces
restent des `StaticBody3D` statiques sur le calque `16`. `V` permet de
revenir à la caméra libre pour construire, démonter ou inspecter, puis de
reprendre la marche.

Dans le menu radial (`B`) : la souris vise une catégorie, la molette change
l'aperçu de pièce, le clic gauche confirme et `B`, Échap ou le clic droit
ferment sans changer de pièce. Les sept quartiers affichent un aperçu dessiné
de la pièce et un libellé court de catégorie ; le libellé actif est accentué.
En mode FPS, l'ouverture du radial suspend regard et déplacement puis les
restaure à la fermeture.

## Trame et profils P0.1.3

Trame commune : module 2 m, sous-module 1 m, hauteur de mur et de poteau 2,5 m,
origine `bottom_center`, 1 unité Godot = 1 m.

| Profil | Rôle | Catégorie | Dimensions (L × H × P) | Usage |
| --- | --- | --- | --- | --- |
| `foundation` | foundation | foundations | 2,00 × 0,30 × 2,00 | Plateau 2 × 2 m, juxtaposition par bords |
| `floor` | floor | floors | 2,00 × 0,14 × 2,00 | Plancher, posable au sol sur fondation ou en hauteur sur murs, demi-murs, poutres, poteaux |
| `small_floor` | small_floor | floors | 1,00 × 0,14 × 1,00 | Sous-module 1 × 1 m |
| `floor_opening` | floor_opening | floors | 2,00 × 0,14 × 4,00 | Ouverture de plancher 2 × 4 m : trou clair 1,90 × 4,00 m entre deux bandeaux de rive de 0,05 m ; se pose sur murs/poutres/poteaux ou contre un plancher supérieur |
| `wall` | wall | walls | 2,00 × 2,50 × 0,14 | Mur 2 m |
| `half_wall` | half_wall | walls | 1,00 × 2,50 × 0,14 | Demi-largeur 1 m |
| `door_frame` | door_frame | openings | 2,00 × 2,50 × 0,14 | Encadrement de porte, passage clair 0,90 × 2,10 m |
| `window_wall` | window_wall | openings | 2,00 × 2,50 × 0,14 | Mur à fenêtre, passage clair 1,00 × 1,00 m, allège 0,90 m |
| `post` | post | structure | 0,22 × 2,50 × 0,22 | Poteau de coin/intersection, empilement, support de plancher |
| `beam_1m` | beam | structure | 1,00 × 0,22 × 0,22 | Poutre 1 m entre poteaux, support de plancher |
| `beam_2m` | beam | structure | 2,00 × 0,22 × 0,22 | Poutre 2 m entre poteaux, support de plancher |
| `stair` | stair | access | 2,00 × 2,64 × 4,00 | Escalier provisoire 12 marches, largeur utile 1,60 m, montée vers +Z local |
| `workbench` | workbench | furniture | 1,40 × 0,85 × 0,70 | Établi existant, GLB conservé |

Toutes les pièces construites restent sur le calque `16` ; l'aperçu reste sans
collider (calque `32`) et non bloquant.

## Modularité — causes identifiées et corrigées

Les murs et planchers 2 × 2 ancrés sur les bords étaient déjà à faces planes
(joints testés sur les quatre orientations). Les espaces/écarts de jonction
P0.1.2 venaient du **choix des ancres de support du plancher supérieur** :

- un plancher posé sur un **demi-mur** de 1 m était centré sur le milieu du
  demi-mur (`±0,5 m`) au lieu du centre de la tuile, soit un décalage de
  0,50 m ; de même pour une **poutre de 1 m** centrée sur une demi-arête ;
- un plancher posé sur un **poteau central** choisissait une ancre de coin et
  se décalait d'un mètre ;
- une **ouverture de plancher** 2 × 4 m pouvait être alignée sur deux paires de
  tuiles différentes sans référence à l'escalier placé dessous.

Corrections P0.1.3 : ancres `support_half_*`, `support_beam_half_*` et
`support_post_center` ; sélection d'ancre par **couverture d'échantillons** de
l'empreinte au-dessus des supports inférieurs et orientation, au lieu de la
seule distance au centre le plus proche ; bonus d'alignement de l'ouverture sur
l'escalier existant ; ancres de continuation murale sur les rives de
l'ouverture ; les planchers et ouvertures acceptent leurs jonctions latérales
réciproques. Les tests mesurent les faces extérieures des joints
mur/plancher/demi-mur/poutre 1 m/poteau central/ouverture (écart ≤ 1–2 mm).

Les ancres de portes/fenêtres sont inchangées : passages clairs 0,90 × 2,10 m
et 1,00 × 1,00 m, allège 0,90 m, colliders composites ajourés (3 boîtes pour
la porte, 4 pour la fenêtre).

## Escalier et ouverture de plancher

- **Escalier** : emprise 2 × 4 m sur deux modules, hauteur 2,64 m (du dessus
  du plancher bas au dessus du plancher haut), 12 marches de **0,22 m** de
  hauteur et **0,333 m** de giron, largeur utile **1,60 m**, pente
  **33,4°**. L'ancre `base` est décalée de 1 m vers +Z local : viser le centre
  d'une tuile de plancher place l'escalier à cheval sur cette tuile et la
  tuile précédente, montée vers +Z local.
- **Ouverture de plancher** : profil `floor_opening` 2,00 × 0,14 × 4,00 m,
  trou clair 1,90 × 4,00 m encadré par deux bandeaux de rive de 0,05 m. Elle
  se pose sur les sommets de murs/poutres/poteaux ou contre un plancher
  supérieur ; le solveur choisit alors l'alignement sur l'escalier déjà posé.
  Ses rives portent des ancres murales (`wall_w_n/s`, `wall_e_n/s`) pour
  poursuivre les murs du deuxième niveau au-dessus de l'ouverture.
- Un plancher plein posé à travers l'escalier est refusé par collision ;
  l'ouverture laisse passer l'escalier sans collision. Les tests FPS montent
  et descendent les 12 marches **sans saut** (step-up du contrôleur existant)
  et sans traversée ; un rayon vertical au-dessus de l'escalier confirme que
  la tête reste dégagée à travers l'ouverture.

## Construction sur plusieurs niveaux

- Plancher supérieur sur sommet de mur (`top_center`), poutre (`top_center`)
  ou poteau (`top`), à 2,94 m au-dessus d'un rez-de-chaussée sur fondation.
- Murs, encadrements de porte, murs fenêtre et demi-murs se poursuivent au
  deuxième niveau sur les bords du plancher supérieur (base à 3,08 m) ou sur
  les rives de l'ouverture de plancher.
- Règles de collision bornées : joints structurels tolérés seulement dans une
  enveloppe locale (murs/poutres/poteaux/ouvertures), poteau/support autorisé
  uniquement en rive, poutres limitées à une pénétration locale ; pas
  d'intégrité structurelle avancée ni d'effondrement.

## Kit visuel primitif en bois et assets réutilisés

| Asset réutilisé | Origine | Emploi dans le kit |
| --- | --- | --- |
| `assets/environment/construction/ostravon-pine-plank.glb` (planche 2,00 × 0,044 × 0,182 m, 12 triangles) | copié depuis `Assets-Ostravon/Asset-Factory/productions/harvest-construction-v01/glb/` | platelage fondations/planchers, parement avant/arrière des murs et demi-murs |
| `assets/environment/forestry/ostravon-pine-log.glb` (bûche 2,00 × 0,253 × 0,252 m, 384 triangles) | projet FPS Sandbox existant | poteaux et poutres 1 m/2 m |
| `assets/objects/ostravon-workbench-primitive-v01_Wood_Weathered_Color.jpg` | projet existant | matériau bois triplanaire des boîtes procédurales (fondation, solives, cadres porte/fenêtre, escalier 12 marches, bandeaux d'ouverture) |
| `assets/objects/ostravon-workbench-primitive-v01.glb` | projet existant | établi conservé inchangé |

Aucun nouvel asset définitif n'est produit : les dimensions logiques, ancres
et collisions restent la seule autorité du profil JSON. Le contrat de
préparation de la Construction Asset Factory (dimensions, pivot, ancres,
collisions, matériaux, UV, orientation, inventaire et workflows) est consigné
dans le Vault privé, pas dans ce dépôt.

## Ergonomie P0.1.3

- Réticule central coloré : vert quand le placement est valide, rouge quand il
  est refusé, ambre quand une pièce est visée pour le démontage.
- Surbrillance de démontage renforcée, cible « Démontage visé » colorée dans
  le HUD, nom de pièce affiché ; clic droit démonte uniquement la pièce
  surlignée.
- Marqueur d'ancre jaune légèrement agrandi, aperçu translucide conservé.
- HUD compact : vue (caméra libre/FPS), pièce, mode de placement, rotation,
  nombre de pièces, cible, démontage visé, dernière action et rappel des
  touches (`V`, `B`, `M`, `Tab`, `1–9`, clics, Échap).
- Menu radial à sept catégories, aperçus dessinés, libellés courts, molette
  et confirmation ; les trois modes de placement `M` sont inchangés.

## Recette humaine — cabane à deux niveaux jouable

La scène `construction_recette.tscn` démarre en **Joueur FPS** devant la
cabane préconstruite (4 × 8 m, deux niveaux : 2 × 4 modules au sol, loft à
l'étage avec ouvertures).

1. **Entrée** : depuis le spawn extérieur nord, avancer vers la porte (ZQSD) :
   le marchepied de porche (0,22 m) puis le plancher (0,44 m) se franchissent
   sans saut ; la porte laisse passer le joueur, le mur plein la bloque.
2. **Rez-de-chaussée** : entrer dans la pièce, longer le couloir est jusqu'au
   pied de l'escalier situé dans la bande ouest (centre x = 0, première
   marche à z ≈ 1 m), puis monter vers +Z (sud) sans saut. Vérifier que le
   joueur reste sur les marches et ne traverse ni les murs ni le plancher.
3. **Étage** : le palier haut arrive au niveau du plancher supérieur
   (3,08 m) sur la tuile ouest sud ; traverser le loft vers l'est en passant
   au-dessus du vide de l'ouverture 2 × 4 m, vérifier les fenêtres et
   l'absence de blocage.
4. **Descente** : revenir au palier, descendre l'escalier vers -Z jusqu'au
   rez-de-chaussée ; vérifier que la descente se fait sans saut ni chute à
   travers les marches.
5. **Construction alternative** : appuyer sur `V` pour passer en caméra libre,
   inspecter la cabane, démonter une pièce (clic droit) puis la reposer ou
   ajouter un mur/une ouverture ; `V` revient au joueur FPS. `B` ouvre le menu
   radial (libellés de catégories, molette, clic gauche), `M` cycle les trois
   modes de placement. La scène `construction_lab.tscn` permet de construire
   une cabane depuis le sol avec les mêmes pièces.
6. **Points à observer** : jonctions mur/plancher aux angles et à l'étage,
   alignement de l'ouverture sur l'escalier, passage de porte et de fenêtre,
   dégagement de tête dans l'escalier, lisibilité du réticule et du démontage.
   Les observations humaines seront consignées séparément des tests.

## Tests automatisés

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --headless --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  --fixed-fps 60 --script res://tests/construction_p013_test.gd
```

Suites attendues à 0 échec :

- `construction_p013_test.gd` : contrat des profils/kit, jonctions sans espace
  (demi-mur, poutre 1 m, poteau central, ouverture/escalier, mur sur rive),
  scène de recette préconstruite, intégration d'un seul `FpsController`
  existant, collisions mur/porte, montée et descente de l'escalier sans saut,
  radial avec libellés, réticule vert/rouge/ambre ;
- `construction_p011_test.gd`, `construction_lab_test.gd`,
  `construction_p012_test.gd` : non-régression P0.1.1/P0.1.2 (adaptées aux
  contrats explicitement révisés : nombre de profils, escalier P0.1.3,
  ouverture de plancher) ;
- régressions ciblées hors construction : `craft_transaction_test`,
  `inventory_v2_test`, `harvest_transaction_test`.

## Limites P0.1.3

- Aucune consommation de ressources, aucun inventaire, aucune transaction :
  P0.2-A1 reste suspendue dans `stash@{0}`.
- Aucune toiture (P0.2-A2), aucun établi fonctionnel/coffre (P0.3), aucun
  graphe d'appuis ou effondrement, aucun portage physique, aucune sauvegarde
  ni réseau. Les collisions/ouverture de l'escalier sont des règles de pose.
- L'activation des collisions joueur/constructions est **locale au
  Construction Lab** (calque 8 + masque 17 du joueur, pièces sur calque 16) ;
  la matrice complète des masques OST-DEC-012 reste à valider avec Erwan.
- Le contrôleur FPS existant apporte sa marche, sa montée de marche, sa chute
  et ses capacités ; le lab désactive son arme et n'ajoute ni animation dédiée
  ni feedback de pas spécifique à la cabane.
- Les marches de l'escalier sont des boîtes solides provisoires et l'ouverture
  n'a pas de garde-corps : la prudence latérale sur l'escalier reste à évaluer
  humainement.
- Kit visuel primitif : planches/bûches existantes et boîtes bois procédurales,
  sans asset définitif ni optimisation de rendu.
- Les ressentis de plaisir/ergonomie/liberté créative, la praticabilité
  perçue et les réglages fins restent à évaluer par la recette humaine.
