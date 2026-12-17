# Construction Lab — P0.1.4

Laboratoire autonome de Construction Factory. **P0.1.4 a fait l'objet d'une
recette humaine partielle le 17 décembre 2026** (voir § « Recette humaine
P0.1.4 — résultats enregistrés ») : les corrections d'entrée, d'escalier, de
fondations, de planchers, de poutres/poteaux, de remplissages, de porte, de mur
derrière l'escalier et de démontage sont confirmées OK ; deux défauts restent
(artefacts aux angles, poteaux dépassant des plateformes) et ont motivé
l'expérimentation **P0.1.5** décrite dans [`README_P015.md`](README_P015.md).
**P0.1.5 a été validée par Scott (16 OK, 0 AM, 0 KO, 0 NT) sur `cef369c`** :
option B retenue, contrat V2 `2.0.0-review` prêt pour validation commune avec
Erwan. Le **kit pilote B.2** expérimental est intégré dans une scène isolée
décrite dans [`README_B2.md`](README_B2.md), en attente de recette humaine.
P0.1.4 n'est donc **pas entièrement validée** : les critères non explicitement
évalués restent non validés. Aucun changement n'est apporté à First Playable,
au menu principal, à `dev`, au serveur DEV, à #91 ou à l'Asset Factory B.1. Le
travail P0.2-A1 reste suspendu dans `stash@{0}` : aucune ressource consommée,
aucun inventaire, aucune transaction, aucun réseau, aucune persistance, aucun
asset définitif.

## Lancement

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  res://labs/construction_lab/construction_lab.tscn
```

Nouvelle scène de recette P0.1.4 (cabane + stations séparées + zone vide) :

```powershell
& 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' `
  --path 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox' `
  res://labs/construction_lab/construction_recette_p014.tscn
```

La scène P0.1.3 `construction_recette.tscn` est conservée (cabane 4 × 8 m,
48 pièces) pour la non-régression et la recette d'entrée/escalier.

## Commandes

| Entrée | Action |
| --- | --- |
| `V` | basculer Caméra libre ↔ Joueur FPS (contrôleur existant) |
| `T` | en caméra libre : placer le joueur au sol sous la caméra et passer en FPS |
| `F3` | activer/désactiver le debug (ancres, pivots, volumes de collision, motif détaillé) |
| ZQSD / WASD | vol en caméra libre ; déplacement du joueur FPS |
| Souris | regard libre / regard FPS ; clic gauche poser, clic droit démonter |
| Espace / Ctrl | vertical en caméra libre ; saut / accroupissement en FPS |
| `B` | menu radial de construction (7 catégories, aperçus, molette, clic gauche) |
| `M` | Accrochage intelligent → Grille magnétique → Placement libre |
| `Tab` / `Maj+Tab` | changer d'ancre compatible |
| `1`–`9` | raccourcis P0.1.1 conservés (fondation, plancher, petit plancher, mur, demi-mur, poteau, poutre 1 m, poutre 2 m, établi) |
| `R` / `Maj+R` / molette | rotation par pas (90° modulaire, 22,5° libre) |
| `Échap` | libérer la souris ; le ciblage/démontage est alors désactivé et affiché « aucune » |

Le contrôleur existant `player/fps_player.tscn` est réutilisé tel quel (un seul
`FpsController`, arme de gunplay désactivée dans le lab). Le joueur utilise le
calque `8` et le masque `1 | 16` (17) ; les constructions restent statiques
sur le calque `16` (OST-DEC-012). Seule cette instance de lab règle
`max_step_height = 0.46 m` pour franchir naturellement les seuils de plancher
modulaires à 0,44 m ; le contrôleur partagé n'est pas modifié.

## Causes racines reproduites et corrections P0.1.4

| Défaut humain | Cause racine mesurée | Correction P0.1.4 | Preuve automatisée |
| --- | --- | --- | --- |
| Planchers semblant léviter | Platelage visuel à `y=0.096..0.14`, solives internes récessées à `0.96 m` du bord : bande vide de 9,6 cm sur tout le pourtour entre support et plancher | 4 rives de pourtour pleine largeur/hauteur `0..0.096 m` sous le platelage ; aucun changement des collisions/dimensions | 4 rims couvrent les 4 bords ; capture réelle `p014_cabin_front/west.png` |
| Artefacts aux angles de murs | Deux murs perpendiculaires se chevauchent sur `0.14 × 0.14 × 2.5 m` avec faces extérieures et dessus coplanaires | Règle visuelle générique : murs X pleine largeur, murs Z coupés de l'épaisseur du mur X (0,14 m) au raccord ; collisions/ancres inchangées, ordre indifférent, reconstruit à la pose/dépose | Méta `_wall_trim_*` = 0,14 m ; captures avant/après |
| Superposition de fondations incorrecte | Aucune ancre verticale ; le mode libre empilait sur le dessus et tolérait 2 cm de recouvrement (marge de requête 0,02) | Ancres `top_center → base` : empilement exact +0,30 m ; marge de collision ramenée à 0,002 m ; le chevauchement libre de 1 cm est refusé | Empilements à 0,30/0,60 m, plancher à 0,90 m, overlap 1 cm → COLLISION |
| Poutres impossibles / trop restrictives | Le solveur exigeait `normale candidate · -normale cible ≥ 0,9` : les ancres `beam_pz/nz` (normales perpendiculaires aux extrémités ±X) étaient rejetées ; une poutre existante masquait aussi la face du poteau | Suppression du seuil de normale candidat (alignement par repère ancre) ; extrémités de poutre acceptent `post` et `beam` ; fallback d'ancre occultée ; joint poutre/mur en bande haute de 0,34 m (top plate) | 4 directions, 3 poutres sur un même poteau, prolongement colinéaire, angle 90° par `R`, ordre poutre→mur |
| Mur/porte/fenêtre impossible entre deux poteaux | Le rayon horizontal traverse le vide entre poteaux ou touche un poteau/stair sans ancre murale ; aucune « tranche » verticale de mur n'était ciblable | **Slots verticaux de visée** au-dessus des ancres murales des planchers/fondations/ouvertures (hauteur 2,5 m) ; un rayon qui traverse le plan du slot cible l'ancre même si la géométrie est occultée | Mur, porte et fenêtre posés entre poteaux en visant à hauteur de mur ; porte 0,90 × 2,10 m, fenêtre 1,00 × 1,00 m |
| Impossible de fermer le mur derrière l'escalier | Le premier impact est le corps de l'escalier, sans ancre murale compatible | Slot vertical du bord de plancher derrière l'escalier, vérifié sans collision avec la largeur 1,60 m de l'escalier | Mur ouest posé à `x=-0,93` avec escalier présent ; slot=true |
| Saut quasi obligatoire pour entrer | Seuil terrain→plancher = 0,30 + 0,14 = 0,44 m > `max_step_height` 0,26 m ; la marche de porche P0.1.3 était un correctif spécifique à la cabane | Suppression de la marche de porche ; réglage local du lab à 0,46 m sur le contrôleur existant | Entrée directe sans saut sur `construction_recette.tscn` |
| Escalier très désagréable | 12 boîtes de marches solides : le contrôleur sautait de 0,22 m à chaque marche | Collision de marche **wedge convexe solide** sous les marches visuelles : pente continue 33,4°, même volume/empreinte, aucun changement visuel ni de profil | Voir mesures ci-dessous |
| Cible de démontage affichée ≠ démontage | Le survol/highlight continuait quand la souris était libérée (ou hors capture FPS) alors que le clic droit était ignoré ; cible périmée | Survol et surbrillance uniquement si le pointeur de construction est actif ; libération/ciblage radial effacent la cible ; message explicite si souris libérée | Cible affichée = uid supprimé ; libération → uid 0 et HUD sans uid |

### Mesures escalier avant/après (contrôleur FPS existant, 60 Hz)

| Mesure | P0.1.3 (marches solides) | P0.1.4 (rampe convexe) |
| --- | --- | --- |
| Montée : `max Δy` joueur / caméra par frame | 0,222 m / 0,104 m | **0,034 m / 0,036 m** |
| Montée : frames avec saut vertical > 0,12 m / inversions | 11 / 10 | **0 / 0** |
| Descente : `max Δy` joueur / caméra par frame | 0,193 m / 0,111 m | **0,051 m / 0,054 m** |
| Descente : frames avec saut > 0,12 m / inversions | 4 / 0 | **0 / 0** |
| Saut (`last_jump_airtime`) | non requis | **0** |
| Entrée sans marche de porche | bloquée à `z=-1,32` (seuil 0,44 > 0,26) | **franchie jusqu'à `z≈+0,26`, y=0,44** |

Le wedge est généré pour le rôle `stair` à partir de `base_size` et de la
largeur des boîtes de marche : prisme triangulaire plein de `x ±0,80`,
`z ±2,00`, dessus incliné de `y=0` à `y=2,64`. Les `collision_boxes` du profil
restent les 12 boîtes de marche pour les requêtes de pose ; le corps physique
utilise le wedge solide (pas de traversée sous pente, ordre de pose préservé).

## Ergonomie et debug

- **F3** (désactivé par défaut) : overlay `ConstructionDebugOverlay` avec pivots
  (croix cyan), ancres (croix jaune + normale + tangente + `span`), volumes de
  collision logiques (boîtes orange) et volume d'aperçu (vert). Le HUD ajoute
  une ligne `DEBUG F3` : code et libellé du motif de refus, uid/cible, ancre
  cible → ancre pièce, index/nombre de candidats, nombre d'ancres candidates,
  slot utilisé et distance d'accrochage.
- Ciblage : le **slot vertical** d'un bord de plancher/fondation/ouverture est
  une grande zone de visée (2,5 m de haut) ; plus besoin de viser précisément le
  centre d'une arête ou de contourner un poteau/un escalier.
- Réticule : vert valide, rouge refusé, ambre pièce visée pour le démontage ;
  HUD compact ; `T` place le joueur sous la caméra libre pour tester une station
  en FPS puis `V` revient à la caméra libre.
- Surbrillance de démontage renforcée (alpha 0,55), nom et uid surlignés dans
  le HUD ; clic droit démonte uniquement l'uid réellement affiché.

## Matrice explicite des assemblages P0.1.4

| Assemblage | Statut | Ancres / règle | Remarque |
| --- | --- | --- | --- |
| Fondation → fondation horizontal | **Autorisé** | `side_px/nx/pz/nz → side_nx/px/nz/pz` | 2,00 m exact, rotations 90° |
| Fondation → fondation vertical | **Autorisé** | `top_center → base` | +0,30 m exact, empilement répétable |
| Fondation → poteau | **Autorisé** | `post_* → base` | coins/milieux/centre ; **débord de poteau .11 m suspendu (contrat dimensionnel)** |
| Poteau → poteau vertical | **Autorisé** | `top → base` | +2,50 m ; pas d'empilement latéral |
| Poteau → poutre (+X/-X/+Z/-Z) | **Autorisé** | `beam_px/nx/pz/nz → end_a/end_b` | 4 directions, rotations et plusieurs poutres sur un même poteau |
| Poutre → poutre prolongement | **Autorisé** | `end_a/end_b → end_a/end_b` | colinéaire bout à bout, 2 m / 1 m |
| Poutre → poutre perpendiculaire | **Autorisé au bout avec `R`** | `end_* → end_*` + rotation 90° | pivot autour du point de jonction ; T en milieu de poutre sans poteau : **non supporté** |
| Poutre → mur (top plate) | **Autorisé en bande haute** | collision poutre/mur : sommet à ±0,26 m du sommet mur, parallèle, recouvrement épais. ≤0,26 m | Une poutre enterrée au milieu du mur reste **refusée** |
| Mur → mur horizontal | **Autorisé** | `side_px/nx → side_nx/px` | 2 m + 1 m compatible, angle par `R` |
| Mur/door/window → mur vertical | **Autorisé** | `top_center → base` | +2,50 m exact (mur → porte → fenêtre testé) |
| Mur/porte/fenêtre entre poteaux | **Autorisé par slot vertical** | slot de bord de plancher/ouverture, aligné sur la ligne mur `±0,93 m` | **décalage d'axe poteau/mur .07 m suspendu (contrat dimensionnel)** |
| Mur derrière/le long de l'escalier | **Autorisé par slot vertical** | slot de bord libre, collision vérifiée | Refusé si le mur traverse réellement le volume de l'escalier |
| Plancher sur murs / demi-murs / poutres / poteaux | **Autorisé** | `top_center/top → support_*` | ancres quart/demi/centre, alignement par couverture d'empreinte |
| Escalier sur plancher/fondation | **Autorisé** | `top_center → base` (décalage +1 m Z) | `ground_allowed=false`, emprise 2 × 4 m |
| Ouverture de plancher sur mur/poutre/poteau ou contre plancher | **Autorisé** | `support_*`, `side_px/nx_n/s` | choisit l'alignement sur l'escalier existant |
| Mur périphérique sur rive d'ouverture | **Autorisé** | `wall_w/e_n/s` + slot | 4 modules testés en cabane |
| Plancher plein à travers l'escalier | **Refusé collision** | wedge solide vs boîte plancher | l'ouverture de plancher laisse passer |
| Chevauchement libre > 2 mm / poutres colinéaires superposées / poteau dans support | **Refusé collision** | marge 0,002 m, tolérances de joint bornées | pas de désactivation globale des collisions |

## Contrat dimensionnel — incompatibilité identifiée, options suspendues

L'audit P0.1.4 confirme une incohérence du référentiel 2,00 m actuel :
- fondation/plancher : empreinte **2,00 × 2,00 m** (bords à ±1,00) ;
- mur/porte/fenêtre : largeur **2,00 m**, épaisseur **0,14 m**, ligne d'axe à
  **±0,93 m** (face extérieure à ±1,00) ;
- poteau : section **0,22 × 0,22 m** ; ses ancres de coin de plateforme sont à
  **±1,00 m**, donc son axe est à 0,07 m de l'axe du mur et son corps dépasse
  de **0,11 m** hors du coin de plateforme (x=[0,89 ; 1,11] pour un bord à 1) ;
- poutres 1/2 m : longueur entre axes de poteaux espacés de 1/2 m, cohérente
  avec les ancres poteau mais pas avec des poteaux rentrés de 0,11 m.

Trois sections de largeur différente (panneau 2,00, mur 0,14 centré à 0,07 du
bord, poteau 0,22 aux coins) ne peuvent pas être simultanément à fleur du même
bord de 2,00 m. Une modification du contrat dimensionnel partagé (Asset Factory
B.1) **n'a pas été appliquée silencieusement**. Options soumises à Scott :

- **Option A — conserver le contrat 2,00 m actuel (recommandée pour ne pas
  casser B.1)** : acter le poteau aux coins comme poteau de charpente avec
  débord 0,11 m et le décalage mur/poteau 0,07 m comme Reveal assumé ; P0.1.4
  conserve les corrections d'ancres/règles/visuels ci-dessus.
- **Option B — trame sur axes de poteaux 2,00 m** : poteau 0,22 centré aux
  nœuds de la trame ; murs/portes/fenêtres **1,78 m** de large utile entre
  poteaux (ou 2,00 m centre-à-centre avec demi-poteau couvert) ; planchers et
  fondations redéfinis entre axes (2,00 m) ou avec rive périphérique ; poutres
  1/2 m inchangées ; impact fort Asset Factory B.1 et tests P0.1.1 à migrer.
- **Option C — aligner poteau sur le mur** : réduire le poteau à 0,14 m de
  section (ou épaissir le mur à 0,22 m), recentrer les ancres de coin à 0,93 m
  pour supprimer le débord ; impact sur poteaux/poutres 0,22 et sur B.1.

Tant que Scott/Erwan n'ont pas choisi, les défauts « poteaux dépassant les
coins » et « décalage d'axe mur/poteau » restent **documentés et non corrigés**
par changement de dimensions ; les règles d'assemblage et de ciblage P0.1.4
sont génériques et compatibles avec l'option A.

## Nouvelle scène de recette P0.1.4

`construction_recette_p014.tscn` démarre en FPS devant la cabane (48 pièces,
sans marche de porche) et contient 64 pièces de stations (112 au total) + 7
panneaux `Label3D` :

| Zone | Emplacement | Contenu / usage |
| --- | --- | --- |
| Cabane 2 niveaux | centre, `x[-1..3]`, `z[-1..7]` | 48 pièces, porte, 3 fenêtres, escalier + ouverture, murs périphériques ; tester entrée directe, montée/descente |
| Fondations | ouest-nord, `x[-11..-7]`, `z[-7..-3]` | 2 × 2 fondations + une fondation empilée ; tester juxtaposition/empilement/ordre |
| Charpente | est-nord, `x[5..11]`, `z[-8..-2]` | croix de 5 poteaux + 3 poutres 2 m ; **ajouter la 4e poutre +Z** sur la face sud du poteau central |
| Remplissages muraux | est, `x[4..12]`, `z[1..3]` | 5 poteaux + mur/porte/fenêtre préconstruits sur 3 travées ; **4e travée vide** pour tester mur/porte/fenêtre entre poteaux au slot vertical |
| Jonctions | ouest, `x[-11..-7]`, `z[1..5]` | mur en L sur 4 tuiles ; compléter les côtés est/sud, tester T/croix/angles |
| Escalier | est-sud, `x[5..7]`, `z[6..12]` | 3 tuiles au sol, escalier + ouverture + palier haut sur 4 poteaux ; tester montée/descente séparément |
| Construction libre | ouest-sud, zone vide `x[-13..-3]`, `z[7..13]` | aucun préconstruit ; poser librement avec `B`/`M`/`R`/`F3` |

Les obstacles `ObstacleA/B` du lab vide sont retirés de cette scène pour ne pas
empiéter sur les stations. `T` en caméra libre place le joueur sous la caméra
pour tester une station en FPS, `V` revient à la caméra libre, `F3` affiche les
diagnostics.

## Recette humaine P0.1.4 — résultats enregistrés (17 décembre 2026)

Recette de Scott sur le commit `7f4997b` (retour humain consigné sans être
remplacé par les tests automatisés) :

| Point évalué | Résultat humain |
| --- | --- |
| Entrée dans la cabane | **OK** |
| Escaliers | **OK** |
| Superposition des fondations | **OK** |
| Planchers en lévitation | **Corrigé** |
| Connexions poutres/poteaux | **OK** |
| Murs entre poteaux | **OK** |
| Portes entre poteaux | **OK** |
| Mur derrière l'escalier | **OK** |
| Démontage | **OK** |
| Artefacts aux angles | **Défaut restant** |
| Poteaux dépassant des plateformes | **Défaut restant** |

Les autres critères de la grille ci-dessous (dégagement de tête, radial/modes,
F3, construction libre multi-niveaux, etc.) **n'ont pas été explicitement
évalués** et restent donc **non validés**. Les deux défauts restants sont
traités par l'expérimentation isolée P0.1.5 (`README_P015.md`) sans adoption
définitive du nouveau contrat dimensionnel.

## Grille de recette P0.1.4 (questions posées)

1. **Entrée cabane** : depuis le spawn, avancer jusqu'à la porte sans sauter ;
   noter OK/AM/KO (avant : saut quasi obligatoire).
2. **Escalier montée** : monter les 12 marches jusqu'au loft ; noter fluidité
   caméra, accrochages, saut nécessaire ou non (avant : très désagréable).
3. **Escalier descente** : redescendre jusqu'au sol ; noter fluidité/contact.
4. **Dégagement de tête** : vérifier l'absence de collision de tête dans
   l'ouverture 2 × 4 m au-dessus de l'escalier.
5. **Fondations** : sur la station Fondations, poser une fondation adjacente
   puis une fondation sur le dessus ; vérifier superposition exacte, pas de
   décalage vertical.
6. **Planchers** : vérifier sur la cabane et les stations que les planchers ne
   semblent plus léviter (rive visible sous le platelage).
7. **Artefacts** : tourner autour des angles de murs et des portes/fenêtres ;
   vérifier absence de z-fighting/trous/textures déchirées aux jonctions.
8. **Poteaux/poutres** : sur la station Charpente, ajouter la poutre +Z sur le
   poteau central ; vérifier aussi plusieurs poutres sur un même poteau et un
   prolongement/angle poutre-poutre.
9. **Mur entre poteaux** : dans la 4e travée vide des Remplissages, poser un
   mur en visant le slot entre les poteaux à hauteur de mur.
10. **Porte entre poteaux** : même travée, poser l'encadrement de porte ; puis
    mur fenêtre ; vérifier passages clairs 0,90 × 2,10 m et 1,00 × 1,00 m.
11. **Fermeture derrière l'escalier** : sur la station Escalier ou la cabane,
    fermer le mur latéral derrière/le long de l'escalier ; vérifier acceptation
    et absence de collision avec les marches.
12. **Poteaux aux coins** : observer les coins de plateforme ; noter si le
    débord de 0,11 m et le décalage mur/poteau 0,07 m restent gênants et se
    prononcer sur l'option dimensionnelle A/B/C (§ précédent).
13. **Ciblage/démontage** : viser une pièce, vérifier surbrillance + HUD, clic
    droit ; libérer la souris (Échap) et vérifier que la cible affichée
    disparaît et que le démontage est clairement indisponible.
14. **Debug F3** : activer F3, vérifier ancres/pivots/volumes/motif de refus,
    puis désactiver et vérifier que le HUD normal revient.
15. **Menu radial et modes** : `B` (7 catégories, molette, clic gauche), `M`
    (3 modes), `Tab` (ancre), `R` (rotation), `T`/`V` (joueur/caméra).
16. **Construction libre** : dans la zone vide, construire un petit assemblage
    multi-niveaux et vérifier l'absence de régression.

## Tests automatisés

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$proj = 'C:\Users\scott\Documents\Projet par défaut\Jeux vidéo\Ostravon-construction-v01\prototypes\fps-sandbox'
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_p014_test.gd
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_p013_test.gd
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_p012_test.gd
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_p011_test.gd
& $godot --headless --path $proj --fixed-fps 60 --script res://tests/construction_lab_test.gd
```

Vérification en **rendu réel** (sans `--headless`, 4 captures PNG non vides) :

```powershell
& $godot --path $proj --script res://tests/construction_p014_render_test.gd -- --outdir='C:\Users\scott\AppData\Local\Temp\opencode\p014_render'
```

- `construction_p014_test.gd` : 70 vérifications (profils/kit visuel,
  fondations/ordres, poutres 4 directions + top plate, slots muraux/porte/
  fenêtre/derrière escalier, rotation, empilement vertical murs, trims visuels,
  entrée sans saut, fluidité escalier avant/après, debug F3, cible de
  démontage, scène P0.1.4 112 pièces/7 labels/zone vide).
- `construction_p013_test.gd` 86, `construction_p012_test.gd` 99,
  `construction_p011_test.gd` 104, `construction_lab_test.gd` 67 : toutes à 0
  échec (adaptations explicites : escalier ramp, HUD P0.1.4, empilement
  fondation auparavant refusé).
- Régressions ciblées : `craft_transaction_test` 54, `inventory_v2_test` 37,
  `harvest_transaction_test` 43.
- `construction_p014_render_test.gd` : 5 vérifications de rendu réel.

## Limites P0.1.4

- **Validation humaine P0.1.4 partielle** : la recette humaine du 17 décembre
  2026 confirme les points listés ci-dessus, mais les autres critères non
  évalués restent non validés ; les mesures automatiques ne remplacent pas le
  plaisir, la fluidité ressentie, l'ergonomie et la liberté créative. Les deux
  défauts restants (artefacts aux angles, poteaux dépassant des plateformes)
  restent ouverts sur le contrat P0.1.4 et sont étudiés en P0.1.5.
- **Contrat dimensionnel suspendu** : débord des poteaux aux coins (0,11 m) et
  décalage d'axe mur/poteau (0,07 m) non modifiés ; options A/B/C à valider.
  T en milieu de poutre sans poteau non supporté.
- P0.2 non entamée : pas de toiture, ressources, coffre/établi fonctionnel,
  intégrité avancée, portage, sauvegarde, réseau. Kit visuel primitif toujours
  provisoire (pas de refonte artistique, pas d'asset définitif).
- La rampe d'escalier est un prisme solide sous les marches visuelles ; les
  pieds en vue troisième personne peuvent clipser légèrement les marches
  visuelles, sans effet sur la caméra FPS ni les collisions de pose.
- Le mode libre reste permissif sur les surfaces autorisées ; seules les
  collisions hors tolérances (0,002 m, joints bornés) sont refusées.
