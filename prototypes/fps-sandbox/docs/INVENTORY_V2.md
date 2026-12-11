# Inventaire V2 — interface et HUD d'accès rapide

État : P1.1 intégré sur `feat/inventory-harvesting-integration`. Grille 5 × 4
configurable, détails au survol, zone de dépôt explicite, HUD en bas au centre,
icônes PNG pour six objets (silhouettes vectorielles en secours).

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
- Les raccourcis affichent la touche configurée, une icône et une quantité. Les touches 4–9 sélectionnent les six cellules par défaut ; 1–3 restent dédiées aux commandes d’armes (pistolet, secondaire, sniper). Les deux groupes sont reconfigurables dans les paramètres. Le sniper n’est pas représenté par une cellule de la barre. Le rôle
  (`ARME I`, `OUTIL`…) n'apparaît plus qu'en infobulle, et seulement si
  l'emplacement est vide.
- Les retours sont transitoires (`ASSIGNÉ` / `REFUSÉ`) et s'effacent seuls.
- Un HUD d'accès rapide à six emplacements apparaît en jeu, **en bas au centre**,
  compact, semi-transparent, numéro + icône + quantité, emplacement actif
  souligné par l'accent. Il disparaît quand l'inventaire ou le menu pause est
  ouvert. La munition n'y est **plus dupliquée** : elle reste dans le bloc d'arme
  en bas à droite, rendu plus compact.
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

Le modèle ne change pas : `InventoryContainer`, `InventoryQuickbar` et
`ItemCatalog` sont inchangés. Les règles de spécialisation de DEC-009 restent
appliquées par `InventoryQuickbar._accepts` (armes en 1–2, outil en 3, soin en
4, bouclier en 5, libre en 6). Une assignation hors catégorie est refusée.

L'emplacement actif du HUD est un état d'affichage : c'est le dernier
emplacement de raccourci sélectionné ou recevant une assignation acceptée. Il
ne déclenche encore aucun équipement réel.

## Équipement (P2)

- **Un clic sur un raccourci équipe ce qu'il porte** : la case 1 ou 2 appelle
  les commandes d'armes existantes (`weapon_slot_1`, `weapon_slot_2`), les cases
  3 à 6 équipednt l'outil via `InventoryToolEquipment`. **Un second clic sur la
  case active met les mains libres**, tout comme `holster_weapon` (0).
- **L'état est unique** : outil porté → l'arme est rangée ; arme portée →
  l'outil est rangé. Une case ne montre donc jamais deux équipements à la fois.
- **Pas de tir avec un outil** : l'arme étant rangée, `GunplayWeapon` refuse la
  détente (`FireStatus.STOWED`). Un **clic gauche provisoire** fait alors
  balayer l'outil (`ToolView.swing()`), sans récolte à cette étape.
- **La surbrillance suit l'état réel** : l'outil porté, sinon l'arme portée,
  sinon la dernière assignation acceptée. Le rafraîchissement est piloté par les
  signaux `weapon_changed` et `equipment_changed` — plus seulement par les
  mutations du sac, ce qui laissait la mauvaise case allumée pendant un
  changement d'arme.
- **La munition n'apparaît que portée** : rangé ou outil en main, le bloc d'arme
  perd son compteur et la bandeau ne le répète jamais.
- **Les six objets d'origine ont leur GLB** : au sol dans le volume de ramassage
  (boîte de collision simple, inchangée) et en main pour les outils. Les autres
  objets gardent leur cube provisoire.

Le raccourci `weapon_slot_3` reste la commande de l'arme de précision
d'Erwan et n'a **pas** été rebindé : équiper un outil se fait au clic sur la
case, pas au clavier.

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

## Séparation des piles — reporté

Le modèle est compatible : `InventoryContainer.transfer_to` accepte déjà une
quantité partielle et `first_free_slot()` trouve la destination. Ce qui manque
est l'affordance d'interface : la V3 n'a ni menu contextuel ni sélection
multiple, et le clic droit entre en conflit avec le lancement de
glisser-déposer du `Button` (Godot déclenche `_get_drag_data` sur n'importe
quel bouton pressé).

Intégration ultérieure, sans toucher au conteneur : rendre le bouton conscient
du bouton pressé dans `inventory_item_slot.gd`, puis ajouter une action de
division vers le premier emplacement libre en réutilisant `transfer_to`. La
variante avec montant viendra après.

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

- Six objets du catalogue ont une icône PNG d'origine ; les autres gardent la
  silhouette vectorielle générée à l'exécution, qui sert aussi de secours.
- Les emplacements 1–2 affichent les armes du `GunplayWeapon` ; ils ne sont pas
  éditables depuis l'inventaire et leur munition n'est plus répétée dans le HUD.
- Sélectionner un raccourci ne change pas l'arme équipée ni l'objet en main.
- Pas de navigation clavier/manette dans la grille, pas de localisation des
  rares libellés.
- Aucune adaptation aux écrans de forme autre que 16:9 ; les résolutions
  1152×648, 1920×1080 et 2560×1440 sont vérifiées par `inventory_layout_test`.

## Tester dans Godot

1. Ouvrir `prototypes/fps-sandbox` avec Godot 4.7.2.
2. Lancer la scène `labs/movement_lab/movement_lab.tscn` (F6) ou le jeu (F5 →
   « Movement Lab et Gunplay Lab »).
3. Hors inventaire : le bandeau à six cases doit être visible **en bas au
   centre**, discret, avec le numéro de chaque case ; la munition reste dans le
   bloc d'arme en bas à droite et n'apparaît jamais deux fois.
4. `Tab` : ouverture, souris libérée, déplacement suspendu, HUD masqué.
5. Cliquer une pile du sac, puis la survoler : la colonne de droite montre
   silhouette, nom, catégorie, poids unitaire, quantité et poids total de la
   pile. Glisser une pile vers OUTIL/SOIN/BOUCLIER/LIBRE, puis l'inverse ;
   vérifier qu'une catégorie incorrecte répond `REFUSÉ` et que la case active du
   bandeau suit la dernière assignation acceptée.
6. Glisser une pile **hors du panneau** : le fond se teinte et indique
   `DÉPOSER AU SOL` quand la visée est libre, `DÉPÔT IMPOSSIBLE` sinon. Sur une
   destination invalide le relâchement est annulé : la pile reste dans le sac,
   ni perdue ni dupliquée.
7. `Tab` : fermeture, souris recapturée, HUD de nouveau visible avec le nouvel
   emplacement actif.
8. Vérifier qu'`Échap` pendant l'inventaire ferme l'inventaire sans laisser le
   jeu figé, puis ouvre le menu pause au second appui.
9. **Équiper** : cliquer la case 3 porte la hache — l'arme se range, le compteur
   de munitions disparaît, la case s'allume. **Recliquer la même case remet les
   mains libres**, comme la touche `0`. Cliquer la case 2 porte la P90 et allume
   la case 2.
10. Clic gauche avec un outil en main : l'outil balaye et **aucune balle ne
    part** ; le bloc d'arme reste sur « rangé ».
11. **Ramassage en 1ʳᵉ puis en 3ᵉ personne** (F2) : la visée suit la caméra
    utilisée, la portée et les obstacles restent mesurés depuis le personnage.
