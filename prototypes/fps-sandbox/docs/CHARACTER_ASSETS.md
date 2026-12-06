# Personnage de prévisualisation Quaternius

Le mannequin masculin UAL sert de modèle provisoire. Le fichier Regular Male de **Universal Base Characters** n’est pas présent dans l’archive Standard examinée. Dans le dossier de modèles pour Godot et Unreal, cette archive fournit les deux Superhero en glTF avec leurs buffers et textures. Aucun de ces modèles n’a été importé.

| Archive Standard consultée | Contenu pertinent observé | Licence |
| --- | --- | --- |
| [Universal Base Characters](https://quaternius.com/packs/universalbasecharacters.html) | Deux modèles Superhero pour Godot et Unreal, éléments de coiffure | CC0 1.0, `License_Standard.txt` |
| [Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html) | `UAL1_Standard.glb`, 43 clips, mannequin masculin | CC0 1.0, `License.txt` |
| [Universal Animation Library 2](https://quaternius.com/packs/universalanimationlibrary2.html) | `UAL2_Standard.glb`, 43 clips, même rig et mannequin féminin distinct sans les animations | CC0 1.0, `License.txt` |

Modèles et animations par **Quaternius**, sous [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Le GLB de prévisualisation contient 30 clips ou poses, un squelette de 65 os et les deux maillages de vue existants. L’outil retire les pistes de l’os racine.

Les six animations ajoutées proviennent des exports locaux KinemIQ. Leurs crédits CC0 1.0, les liens d’origine et la mention de rééchantillonnage à 30 i/s restent intégrés aux métadonnées du GLB. Les fichiers sources restent hors du dépôt. Les animations réutilisent les maillages et matériaux du mannequin.

## Correspondance des clips

| État | Clip ou remplacement |
| --- | --- |
| Repos | `Idle_Loop` |
| Marche et course | `Walk_Loop`, `Jog_Fwd_Loop`, `Sprint_Loop`. Le modèle s’oriente vers le déplacement pour réutiliser les cycles avant latéralement et en recul. |
| Saut, sommet et chute | `Jump_Takeoff_Trim` recadre `Jump_Start`. Le sommet utilise `Jump_Loop`. `Jump_Fall_Derived` mêle le sommet à la première pose de `Jump_Land`. |
| Saut Ninja (F3) | `NinjaJump_Start`, `NinjaJump_Idle_Loop` en vol, `NinjaJump_Fall_Derived` en descente, puis `NinjaJump_Land` au contact. Un second appui restaure le style standard. |
| Réception standard | `Land_Soft_Derived` pour une réception légère. `Jump_Land` pour une vitesse verticale d’au moins 6 m/s à la descente. |
| Accroupi | `Crouch_Idle_Loop` et `Crouch_Fwd_Loop` |
| Glissade | `Slide_Start`, `Slide_Loop` et `Slide_Exit` |
| Allongé | `Crawl_Idle_Loop` sur le ventre. `Crawl_Enter` et `Crawl_Exit` suivent chacun la progression de la posture physique. |
| Rampement | `Crawl_Fwd_Loop` à une cadence proportionnelle à la vitesse mesurée. Les deux boucles de rampement rejoignent une pose commune sur leurs quatre images de bord. |
| Franchissement | `Move_-_vault` échantillonné sur la progression physique. |
| Hissage | `ClimbUp_1m` en dessous de 1,55 m, `Move_-_climb_up_2_m` à partir de 1,55 m. La trajectoire physique fournit la progression visuelle. Une IK indépendante par bras vise le rebord vérifié et se désactive hors de portée. |

Godot retire le suffixe `_Loop` des noms importés et marque les boucles. La lecture des cycles de déplacement suit la vitesse observée, avec des bornes de cadence. Il peut rester du glissement aux pieds, notamment en accroupissement rapide et en changement de direction. Les fichiers `_RM` ont servi uniquement à mesurer les distances de référence. Leur mouvement racine ne pilote pas le jeu.

Le retargeting utilise les matrices de bind inverses des deux rigs pour exprimer chaque rotation dans les repères du mannequin. Les décalages du bassin sont convertis dans le repère du mannequin. Les autres translations et échelles conservent les proportions du mannequin. Le squelette garde les 65 os communs. La dérive horizontale du rampement est retirée du cycle. Pour le parkour, l’ajustement du bassin ramène le déplacement entre début et fin à 12 mm au franchissement et 5 mm au hissage haut, tout en gardant la flexion locale. Les mains et les pieds peuvent encore glisser ou perdre le contact, en particulier lors du transfert au sommet d’un hissage.

`ClimbLedge` a été évalué sur ses pistes sources. Son bassin gagne environ 2,60 m en 0,57 s. Les deux clips de hissage retenus correspondent mieux aux hauteurs du prototype et à la progression du corps en trois phases.

**Commandes de comparaison.** F2 affiche le personnage entier en troisième personne. F3 change de style de saut pour la session. Maj+F2 affiche le bas du corps dans les postures compatibles.

## Réglages d’animation

Ouvrir **F1 → Animations** pour régler les fondus, la cadence du rampement, le décalage résiduel en position allongée, la durée de sortie de glissade, la synchronisation du saut et de la réception, ainsi que le lissage des transitions de posture et du hissage. Le panneau sauvegarde ces valeurs dans le profil local existant. **Rétablir les réglages d’animation** restaure uniquement les valeurs de cette catégorie. Le diagnostic optionnel affiche l’état physique, le clip demandé, la cadence, la phase normalisée et le décalage vertical appliqué en jeu. La correction de contact intégrée au clip est déjà comprise dans la pose.

À 1,20 m/s, le cycle de rampement tourne par défaut à 1,5×, avec une limite de 2,8×. Les variantes accroupie et debout de la sortie de glissade ont une durée visuelle de 0,28 s par défaut. L’animation de sortie accroupie s’arrête avant l’extension complète du clip et se fond dans l’accroupissement. La capsule suit ses propres règles.

Le générateur déforme le maillage CPU et corrige la translation du bassin selon les appuis à chaque phase. Les mesures sur 41 poses importées dans Godot donnent +5 mm au repos allongé, +2 à +18 mm en rampant et +2 à +37 mm sur le clip de relevé. La descente mélangée à la locomotion a ponctuellement atteint −41 mm, contre −13 mm sur le relevé en jeu. Les mesures utilisent le plan du sol du Movement Lab. Elles ne couvrent pas les sols irréguliers ou les contacts continus des membres. Le lissage du hissage conserve les deux clips et la correction des poignets. Des écarts au passage du rebord restent visibles.

### Limite du rampement ventral

La comparaison sur 41 poses du clip source et du clip retargeté montre que les remontées alternées du genou et les changements d’appui sont déjà présents dans le clip KinemIQ. L’écart vertical coude–bassin s’étend de −282 à −17 mm dans la source et de −296 à −22 mm après retargeting. La hauteur du bassin varie de 114 à 294 mm dans la source et de 353 à 450 mm sur le mannequin corrigé. Les proportions du mannequin et la correction des contacts accentuent l’impression de locomotion à quatre appuis. Abaisser le clip entier ferait pénétrer les appuis dans le sol. Le remplacement reste à faire avec un cycle ventral bas qui garde les avant-bras près du sol.

## Pistolet du Gunplay Lab

Le modèle `assets/weapons/quaternius/pistol.fbx` provient du pack **Animated Guns** de **Quaternius**, sous CC0 1.0. Il s’agit du seul modèle du pack importé. Godot expose les clips `PistolArmature|Fire`, `PistolArmature|Reload` et `PistolArmature|Slide`. [Animated Guns Pack](https://quaternius.com/packs/animatedguns.html)

Les clips `Pistol_Idle_Loop`, `Pistol_Aim_Neutral`, `Pistol_Shoot` et `Pistol_Reload` proviennent de la première bibliothèque UAL. La couche de tir en troisième personne anime le haut du corps par-dessus la locomotion. Les avant-bras de la vue FPS réutilisent les triangles, la peau et les matériaux du mannequin. Le pistolet est attaché à la main droite en troisième personne. La prise, la manipulation du chargeur et le cadrage en mouvement restent des poses de prototype. Le son du tir est synthétisé dans le projet. [Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html)

### Présentation en première personne

La vue hybride utilise le sous-maillage d’avant-bras et les clips UAL du mannequin existant. Les bras restent attachés à la poignée dans l’espace de la caméra. Le bas du corps suit le squelette animé en scène. Une découpe du maillage original, refermée au-dessus de la taille et liée au même squelette, remplace l’ancienne sphère. Elle est réservée à la vue FPS compatible. Le corps est légèrement reculé dans la vue locale lorsque le regard plonge pour dégager les jambes. La troisième personne utilise le mannequin entier et la même phase de rechargement.

Le flash, les marques d’impact fugaces et les sons de tir, de manipulation et de confirmation sont générés par le prototype. Les contacts de la main d’appui et du chargeur restent approximatifs selon l’angle.

### Repères de visée et de prise P0.4.7.1

La scène `systems/gunplay/pistol_viewmodel.tscn` contient la hausse, le guidon, le départ du rayon et les repères de chaque main. La correction de la main principale règle sa position et l’orientation du poignet. L’IK de la main d’appui intervient lorsque le repère est à portée et se désactive pendant le rechargement. Les doigts et la manipulation du chargeur restent animés par les clips existants.

Le générateur extrait la coupe de `FpsChest` depuis la surface originale et l’importe masquée par défaut. Les vues de personnage entier et les mannequins gardent leur apparence. Le sous-maillage de bras reprend les bras supérieurs, les avant-bras et les mains de Quaternius.

### Combat en posture basse en troisième personne

Les ressources intégrées ne contiennent aucun clip combinant le tir avec la glissade ou le rampement. Les clips de pistolet existants animent les bras. Le tronc reste piloté par la locomotion en glissade, allongé et en rampant. Une correction des deux poignets selon les prises de l’arme, les épaules et le regard ajuste la pose. La rotation en posture basse est bornée pour éviter de tordre les épaules. Pendant le rechargement, les clips reprennent le contrôle des mains. Le contact précis des doigts et des avant-bras sur les sols irréguliers reste approximatif.

### P90 P0.6.4

Le P90 provient du fichier FBX local du pack **Animated Guns** de Quaternius, sous CC0 1.0. Godot importe `P90Armature|Fire` (0,233 s), `P90Armature|Reload` (0,800 s) et `P90|Fire` (0,233 s). Le prototype joue les deux clips de l’armature et cale leur lecture sur les actions de jeu. Aucun clip de sortie d’arme dédié n’a été importé. Le P90 réutilise le mannequin et ses animations de prise en main. [Animated Guns Pack](https://quaternius.com/packs/animatedguns.html)

## Régénérer le GLB

Depuis la racine du prototype, indiquer à l’outil le répertoire contenant les ZIP originaux et le dossier `KinemIQ/`. Python utilise uniquement sa bibliothèque standard.

```powershell
python -B assets/characters/quaternius/build_preview.py "<dossier des archives>" assets/characters/quaternius/mannequin-preview.glb
godot --headless --path . --editor --import
```

La scène visuelle reçoit un `PackedScene` remplaçable. L’adaptateur FPS lui fournit l’état de déplacement, la vitesse locale observée, la progression de posture, et la durée, la hauteur et la progression du parkour. La scène visuelle ne dépend pas du contrôleur et ne déplace pas l’acteur. Une future représentation distante pourra fournir les mêmes données à partir d’un état répliqué. Le second maillage skinné conserve les pièces du bas du corps pour la vue locale expérimentale.
