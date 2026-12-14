# Inventaire V2 — interface et HUD d'accès rapide

État : P1.1 intégré sur `feat/inventory-harvesting-integration`, puis Quickbar
universelle V0.3. Grille 5 × 4 configurable, détails au survol, zone de dépôt
explicite, HUD en bas au centre à neuf cellules, icônes PNG pour les objets
livrés (silhouettes vectorielles en secours).

## Intention

S'approcher de la sobriété d'ARC Raiders, avec l'instrumentation discrète de
Star Citizen : peu de texte, des surfaces sombres, une seule couleur d'accent,
et une lecture fondée sur les formes plutôt que sur les libellés.

## Ce qui change par rapport à la V1

- Le panneau d'inventaire affiche une grille d'icônes **5 × 4** (capacité
  configurable), une jauge de masse et un panneau de détails : silhouette, nom,
  catégorie, poids unitaire, quantité et poids total de la pile. Les valeurs
  suivent le survol, puis la sélection, sans rien ajouter dans les cases.
- Les descriptions d'objets, les titres de sections et le bouton « Fermer »
  disparaissent. `Tab` ouvre et ferme l’inventaire au clavier ; la croix
  directionnelle bas remplit ce rôle à la manette par défaut. Select/View
  reste réservé au changement de caméra.
- Les raccourcis affichent la touche configurée, une icône et une quantité. Les
  **neuf cellules** sont accessibles par les touches **1 à 9** et acceptent
  **tous les objets** : armes, outils, soins, nourriture, ressources, munitions,
  objets constructibles et futurs types. Aucune catégorie n'est imposée par le
  numéro de case ; le comportement dépend des capacités de l'objet sélectionné.
  Les neuf actions restent remappables dans les paramètres (Interface).
- Les retours sont transitoires (`ASSIGNÉ` / `REFUSÉ` / `CASE VIDE`) et
  s'effacent seuls.
- Un HUD d'accès rapide à **neuf emplacements** apparaît en jeu, **en bas au
  centre**, compact, semi-transparent, numéro + icône + quantité, emplacement
  équipé souligné par l'accent. Il disparaît quand l'inventaire ou le menu pause
  est ouvert. La munition n'y est **plus dupliquée** : elle reste dans le bloc
  d'arme en bas à droite, rendu plus compact.
- Le dépôt se fait en **glissant la pile hors de l'inventaire**, comme à la V3 :
  le fond d'écran donne le retour visuel et n'accepte le relâchement que si la
  visée pointe un sol libre ; une destination invalide annule le geste, la pile
  reste dans le sac.

## Architecture

| Fichier | Rôle |
| --- | --- |
| `ui/inventory/inventory_theme.gd` | Propriétaire unique des couleurs, tailles, rayons et surfaces. |
| `ui/inventory/inventory_overlay.gd` | Panneau `Tab`, grille, détails, bandeau de raccourcis, pilotage du HUD. |
| `ui/inventory/inventory_item_slot.gd` | Case icône + numéro + quantité, glisser-déposer conservé. |
| `ui/inventory/inventory_hud.gd` | Bandeau en jeu, purement présentationnel : il lit la quickbar, ne la modifie jamais. |

Le modèle reste `InventoryContainer`, `InventoryQuickbar` et `ItemCatalog`.
`InventoryQuickbar` ne porte plus de catégorie par case : une cellule référence
soit une instance réelle du sac, soit l'un des trois emplacements d'arme
existants de `GunplayWeapon`. Une instance ne peut être liée qu'à une seule
cellule ; lier la même instance ailleurs déplace le raccourci, sans copier
l'objet.

L'emplacement actif du HUD est l'objet **réellement équipé** : l'arme portée
sinon l'outil porté, sinon aucune case. Une assignation seule n'allume plus la
cellule : c'était la cause du bug où une hache fraîchement déposée ne pouvait
plus être équipée, car le premier appui la croyait déjà active et rangeait les
mains.

## Équipement (P2)

- **Une touche sélectionne le contenu de sa cellule**, jamais son numéro :
  - un outil (`tool`) est équipé via `InventoryToolEquipment` ;
  - une cellule d'arme appelle `GunplayWeapon.request_weapon()` ;
  - une arme d'inventaire (arc) est sélectionnable mais reste sans action de
    main tant que son lot n'est pas livré ;
  - soin, consommable, ressource, munition et objet constructible sont
    assignables et sélectionnables, sans équipement ni consommation.
- **Un second appui sur la cellule réellement équipée remet les mains libres**,
  tout comme `holster_weapon` (0).
- **L'état est unique** : outil porté → l'arme est rangée ; arme portée →
  l'outil est rangé. Une case ne montre jamais deux équipements à la fois.
- **Déplacer un raccourci équipé ne le déséquipe pas** : l'équipement suit
  l'identité de l'instance, pas l'index de la case, et la surbrillance suit.
- **Pas de tir avec un outil** : l'arme étant rangée, `GunplayWeapon` refuse la
  détente (`FireStatus.STOWED`). Un **clic gauche provisoire** fait balayer
  l'outil (`ToolView.swing()`), sans récolte à cette étape.
- **La surbrillance suit l'état réel** : outil porté, sinon arme portée, sinon
  aucune case. Les signaux `weapon_changed` et `equipment_changed` déclenchent
  le rafraîchissement.
- **La munition n'apparaît que portée** : rangé ou outil en main, le bloc d'arme
  perd son compteur et le bandeau ne le répète jamais.
- **Les objets livrés ont leur GLB** : au sol dans le volume de ramassage et en
  main pour les outils. Les autres objets gardent leur cube provisoire.

Les cellules 1 à 3 gardent leurs actions historiques `weapon_slot_1..3` pour
que les laboratoires sans overlay continuent de sélectionner les armes au
clavier ; dans le Movement Lab et le World Lab, l'overlay les route vers les
mêmes cellules universelles que les touches 4 à 9. Aucune action n'est liée à
une catégorie.

## Multi-objets et menu radial

Chaque case contient désormais une **liste ordonnée de références** et un index
mémorisé. Une référence est soit une instance du sac, soit un emplacement
`GunplayWeapon` : aucune copie, aucune capacité supplémentaire, aucune quantité
dupliquée.

- **Glisser-déposer classique** sur une case occupée la remplace explicitement.
- **Ctrl + glisser-déposer** ajoute l'objet à la case sans remplacer les autres.
- **Flux manette Y → A** : déplacer une pile du sac sur une case occupée
  **ajoute** (jamais de remplacement silencieux) ; sur une case vide, elle
  l'assigne. Un déplacement case → case échange les groupes.
- **Clic droit** retire l'objet sélectionné de la case ; **Maj + clic droit**
  vide la case. L'objet réel reste dans le sac.
- **RÉORDONNER** (bouton de contexte, donc accessible manette) fait tourner
  l'objet sélectionné d'un cran dans sa case.
- La case affiche l'icône de l'objet mémorisé, sa quantité, le nombre d'objets
  (`3`) et la position (`2/3`). L'infobulle liste tous les objets associés.

Le **menu radial** est une seconde représentation des mêmes neuf cases :

| Commande | Clavier / souris | Manette |
|---|---|---|
| Ouvrir | Maintenir clic molette | Maintenir LB / L1 |
| Cibler | Déplacement souris | Stick droit |
| Objet suivant | Molette haut | Croix droite |
| Objet précédent | Molette bas | Croix gauche |
| Valider / équiper | Relâcher molette | Relâcher LB |
| Annuler | Échap | B / Rond |
| Mains libres | Centre du radial | Centre du radial |
| Accès direct | Touches 1 à 9 | — |

Neuf segments entourent un centre « MAINS LIBRES ». Le segment ciblé est
surligné, son nom et sa position sont affichés, et les objets précédent/suivant
apparaissent discrètement. Un anneau d'accent marque la case qui contient
l'objet réellement équipé ; une case vide reste sombre ; l'icône affichée est
l'objet mémorisé. Le **défilement ne modifie que l'aperçu** : la mémoire de la
case et l'équipement ne changent qu'au relâchement. Une annulation ou un appui
bref sans déplacement ne change rien.

Pendant l'ouverture : les déplacements restent actifs, la rotation caméra
souris/stick est neutralisée, les tirs/frappes/interactions sont consommés, la
molette est réservée au radial, le monde n'est ni mis en pause ni ralenti. Une
perte de focus, une déconnexion manette, le respawn, le menu pause, Tab ou K
forcent la fermeture sans équipement accidentel.

### Conflits InputMap et choix

- **Clic molette** était la mêlée ; il appartient désormais au radial. La mêlée
  garde `V` et `R3`.
- **LB / L1** était la roulade ; il appartient au radial. La roulade garde `X`.
- **Croix ← / →** restent `toggle_prone` et `holster_weapon` hors radial ; elles
  sont consommées par le radial uniquement quand il est ouvert.
- **Molette** reste le changement d'arme hors radial ; elle est consommée par le
  radial quand il est ouvert.
- **B** reste accroupi hors radial ; il annule uniquement le radial ouvert.
- **Q** reste `move_left` (physique 65, AZERTY) et n'est pas touché.

Les actions `radial_open`, `radial_next`, `radial_previous` et `radial_cancel`
sont remappables dans les paramètres, groupe **Radial**.

## Dépôt d'objet au sol

Le dépôt est câblé : `world_item_field.gd` porte l'entité monde, le ramassage et
l'autorité de transaction. On dépose en **glissant la pile hors du panneau** :
le fond d'écran donne le retour visuel et n'accepte le relâchement que si la
visée pointe un sol libre ; un relâchement sur une destination invalide est
annulé et la pile reste dans le sac.

Contrat respecté :

1. **Identité conservée** : la pile déposée garde son `instance_id`, son
   `item_id` et sa quantité ; elle n'est pas recréée depuis le catalogue.
2. **Transaction atomique** : retirer du sac et créer l'entité au sol réussit
   ou échoue ensemble. Aucun objet ne doit disparaître si le monde refuse le
   dépôt (sol absent, collision, zone interdite).
3. **Pas de perte silencieuse** : un refus laisse la pile dans le sac et
   affiche `REFUSÉ`.
4. **Cible groupée** : un dépôt répété au même endroit alimente un sac de
   butin unique plutôt que de multiplier les entités.
5. **Emplacements de raccourci** : déposer un objet lié à un raccourci libère
   d'abord la référence, puis déplace la pile ; jamais de référence orpheline.
6. **Ramassage symétrique** : reprendre une pile suit les mêmes règles de
   masse et d'empilement que le reste du sac.

Le dépôt vers le monde passe par `_drop_world` / `_probe_world_drop`, jamais par
`_can_drop` / `_drop`, qui ne concernent que le sac et les raccourcis. Une pile
qui échoue reste dans le sac : la transaction est atomique, ce que couvre
`inventory_world_loop_test`.

## Séparation et sélection multiple

Depuis la barre rapide, appuyer vers le bas pour atteindre les actions de la
colonne de détails. Choisir la quantité avec − / + puis **Diviser** crée une
pile dans le premier emplacement libre. La pile d’origine conserve son
raccourci éventuel.

**Multi** permet de choisir plusieurs piles, puis de les déposer. Si le sol
refuse une partie du dépôt, l’interface indique combien de piles ont été
posées ; les autres restent dans le sac. **Transférer** n’apparaît que si la
scène fournit un conteneur de destination. Ce transfert déplace la sélection
entière ou ne déplace rien.

## Commandes manette

Les actions caméra et inventaire sont distinctes et reconfigurables dans les
paramètres. Les anciens profils qui attribuaient les deux actions à Select
conservent la caméra sur ce bouton ; l’inventaire retrouve la croix bas si
elle est libre. Une assignation volontaire sans conflit ou une désassignation
explicite est conservée. Si une commande de jeu existante occupe le nouveau
bouton, elle reste prioritaire et l’inventaire doit être réassigné.
Dans le menu pause, la croix bas reste disponible pour la navigation ;
elle ne déclenche pas l’inventaire ni la caméra.

## Limites connues

- Les objets livrés par l'Asset Factory ont une icône PNG ; les autres gardent
  la silhouette vectorielle générée à l'exécution, qui sert aussi de secours.
- Les trois armes du `GunplayWeapon` ne sont pas des objets de sac : leurs
  cellules référencent l'emplacement d'arme existant, sans copie d'objet ni de
  munition. Elles restent déplaçables et échangeables entre les neuf cases.
- Sélectionner un soin, une ressource ou une munition ne les consomme pas et ne
  crée aucune action de main fictive.
- Les libellés de l’inventaire sont actuellement en français.
- Aucune adaptation aux écrans de forme autre que 16:9 ; les résolutions
  1152×648, 1920×1080 et 2560×1440 sont vérifiées par `inventory_layout_test`.

## Recette humaine V0.1 — 13 décembre 2026

Résultats de Scott :

- **11 critères OK**, **0 KO**.
- **1 critère à améliorer** : aspect visuel et lisibilité.
- **3 critères non testés** : déplacement d'un raccourci, retrait d'un raccourci, essais manette.
- **Ergonomie : 8/10**.

Validé fonctionnellement au clavier et à la souris : Quickbar universelle,
emplacements multi-objets, radial, aperçu/mémoire/équipement, assignation,
défilement, validation, annulation, Tab/K/Échap.

Améliorations esthétiques **reportées, non implémentées** :

- lisibilité et contraste des libellés du radial (nom, précédent/suivant,
  position, compteur) aux petites résolutions ;
- taille de l'anneau et des icônes à 1280 × 720 ;
- lisibilité de la Quickbar compacte et de ses badges de compteur/position ;
- icône dédiée pour le sniper (réutilise actuellement celle du P90) ;
- labels 3D du monde encore visibles derrière le radial (le HUD du laboratoire
  est masqué, pas les Label3D) ;
- vérifier le rendu sur une manette physique et sur les trois critères non
  testés.

## Tester dans Godot

1. Ouvrir `prototypes/fps-sandbox` avec Godot 4.7.2.
2. Lancer la scène `labs/movement_lab/movement_lab.tscn` (F6) ou le jeu (F5 →
   « Movement Lab et Gunplay Lab »).
3. Hors inventaire : le bandeau à **neuf cases** doit être visible **en bas au
   centre**, discret, avec le numéro de chaque case ; la munition reste dans le
   bloc d'arme en bas à droite et n'apparaît jamais deux fois.
4. `Tab` : ouverture, souris libérée, déplacement suspendu, HUD masqué.
5. Cliquer une pile du sac, puis la survoler : la colonne de droite montre
   silhouette, nom, catégorie, poids unitaire, quantité et poids total de la
   pile. Glisser une pile vers **n'importe laquelle des neuf cases** ; vérifier
   que le dépôt est accepté quelle que soit la catégorie. Glisser une case vers
   une autre déplace le raccourci ; un échange swap les deux contenus. Le clic
   droit sur une case retire le raccourci sans détruire l'objet.
6. Glisser une pile **hors du panneau** : le fond se teinte et indique
   `DÉPOSER AU SOL` quand la visée est libre, `DÉPÔT IMPOSSIBLE` sinon. Sur une
   destination invalide le relâchement est annulé : la pile reste dans le sac,
   ni perdue ni dupliquée.
7. `Tab` : fermeture, souris recapturée, HUD de nouveau visible avec le nouvel
   emplacement équipé.
8. Vérifier qu'`Échap` pendant l'inventaire ferme l'inventaire sans laisser le
   jeu figé, puis ouvre le menu pause au second appui.
9. **Équiper** : appuyer sur la touche d'une case qui contient la hache — l'arme
   se range, le compteur de munitions disparaît, la case s'allume. **Réappuyer
   sur la même touche remet les mains libres**, comme `0`. Placer la hache en
   case 1, 3, 6 ou 9 doit produire le même résultat.
10. Clic gauche avec un outil en main : l'outil balaye et **aucune balle ne
    part** ; le bloc d'arme reste sur « rangé ».
11. **Ramassage en 1ʳᵉ puis en 3ᵉ personne** (F2) : la visée suit la caméra
    utilisée, la portée et les obstacles restent mesurés depuis le personnage.
