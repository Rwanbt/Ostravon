# Inventaire V3 — boucle monde

Ramasser et déposer des objets dans le Movement Lab, sans refonte de l'interface
V2 et sans assets définitifs.

## Boucle jouable

- Trois objets de démonstration apparaissent près du spawn : bandage ×5 (id 1001),
  munitions ×24 (id 1002), bois ×4 (id 1003). Chaque pile porte son identité et sa
  quantité dans le prompt ; aucune étiquette permanente ne flotte au-dessus.
- Viser un objet avec le réticule le souligne discrètement (émission) et affiche
  « `E` Bandage ×5 » : nom, quantité et touche uniquement. La touche est
  remappable dans Réglages → Interface → « Ramasser / interagir » (manette :
  bouton 3).
- La visée des petits objets tolère un léger écart (cône de 6°), sans jamais
  dépasser la portée de 2,5 m ni traverser un obstacle : la ligne de vue et la
  première intersection solide restent vérifiées.
- `E` ramasse la pile visée si elle tient : emplacement libre prioritaire, sinon
  fusion dans une pile compatible avec assez de place, sinon refus. Un refus ne
  modifie ni le sac ni le monde. Un ramassage réussi joue une brève contraction
  du volume et affiche « ＋ Bandage ×5 ».
- `Tab` ouvre le panneau V2. Glisser une pile **hors du panneau** la dépose au sol
  dans la direction du regard ; si le regard est horizontal, un point au sol
  devant le joueur est essayé. Pendant le survol, la zone se teinte et affiche
  « Déposer au sol » (possible) ou « Dépôt impossible — viser un sol libre »
  (impossible). Un dépôt invalide laisse la pile dans le sac.
- L'objet déposé repose sur la surface (contact à 2 mm près), sans flottement ni
  pénétration ; le contrôle de chevauchement refuse une place déjà occupée. Il est
  immédiatement ramassable : identité et quantité sont conservées, sans perte ni
  duplication.

## Autorité et état

- `InventoryWorldDrops` (`systems/inventory/inventory_world_drops.gd`) est l'état
  autoritatif : il possède les piles du monde et exécute les transferts via
  `InventoryContainer.transfer_to` / `transfer_group_to`, donc atomiquement.
- `WorldItemField` (`systems/inventory/world_item_field.gd`) est une vue et une
  surface de requêtes : validation du placement (portée 2,5 m, sol à normale
  ≥ 0,95, contact au sol à 2 mm, refus de chevauchement, exclusion de l'acteur),
  surbrillance de la cible, assistance de visée, raycast du réticule. Il ne décide
  jamais de l'état.
- `InventoryDropZone` (`ui/inventory/inventory_drop_zone.gd`) couvre l'écran
  derrière le panneau : « hors du panneau » est exactement la zone qu'il couvre.
  Le panneau V2 et son HUD ne changent pas de structure.

Pour une future autorité serveur, les mêmes appels (`request_pickup`,
`request_drop`, `drop_group`, `pickup_group`) s'exécutent côté serveur derrière
un identifiant de requête, puis l'état est répliqué et `WorldItemField` devient
une vue pure. Aucun multijoueur n'est validé à ce stade.

## Tests

- `tests/inventory_world_drops_test.gd` et `tests/inventory_world_group_test.gd` :
  modèle des dépôts, transferts atomiques, sacs groupés.
- `tests/inventory_world_loop_test.gd` : scène réelle du Movement Lab. Vérifie les
  trois seeds, le ramassage au réticule, l'identité et la quantité, la fusion dans
  une pile pleine, le refus sac plein et le refus de poids sans perte, l'échec de
  dépôt sans perte, le dépôt hors panneau, et l'aller-retour identité/quantité/
  masse.
- `tests/inventory_world_ergonomics_test.gd` : scène réelle. Vérifie la
  surbrillance de la cible, l'assistance de visée (quasi-raté accepté, obstacle
  refusé), le prompt réduit, l'absence d'étiquette permanente, le contact au sol,
  le refus de placement sur l'acteur, les deux états de la zone de dépôt avec un
  hint réellement dessiné, et le retour de ramassage.
- `tests/inventory_v2_test.gd` : contrat de l'interface V2, inchangé.

## Limites

- Objets et silhouettes provisoires ; aucun asset définitif.
- Aucun fichier audio n'existe encore dans le projet : le retour de ramassage est
  uniquement visuel. Un son sera branché quand une ressource appropriée existera.
- Un seul joueur local ; pas de réplication réseau ni de résolution de conflit.
- Les sacs de butin groupés existent dans le modèle mais ne sont pas exposés
  dans l'interface.
- Le dépôt vise le sol devant le regard : pas encore de prévisualisation fantôme
  ni de rotation d'objet.
- Le HUD et le panneau restent ceux de la V2 ; la V3 n'ajoute que la boucle monde.

## Orientations validées — lots #3 / #5 (non implémentées)

Ces orientations sont validées par Scott pour la suite ; elles ne modifient pas le
présent lot et ne constituent pas une roadmap parallèle.

- Division et dépôt partiel des piles (quantité choisie, pas seulement tout ou rien).
- Poids individuel et poids total lisibles dans l'interface.
- Zone des objets à proximité (sac au sol, conteneur, lot voisin).
- Équipements et silhouette du personnage à gauche, stockage à droite.
- HUD unifié en bas à droite : munitions et raccourcis synchronisés avec
  l'équipement actif.
- Inspiration principale ARC Raiders, secondaire Star Citizen.
- Illustrations définitives issues des futurs modèles 3D de l'équipe.

## Playtest

1. Lancer `labs/movement_lab/movement_lab.tscn`.
2. Viser un des trois objets : la cible doit se souligner, le prompt afficher
   `E` + nom + quantité (sans « Ramasser » ni étiquette au-dessus de l'objet).
3. S'écarter légèrement de la cible : elle doit rester ciblée ; se placer derrière
   un obstacle : le ciblage doit échouer.
4. Ramasser avec `E` : contraction brève + « ＋ nom ×quantité ».
5. Ouvrir `Tab`, sélectionner une pile, la glisser hors du panneau : la zone
   indique « Déposer au sol » ; viser un endroit occupé ou l'acteur : « Dépôt
   impossible ». Relâcher : l'objet doit reposer sur le sol, sans flotter.
6. Fermer `Tab`, viser l'objet déposé, le ramasser de nouveau.
7. Remplir le sac puis retenter : le refus doit laisser l'objet au sol.
8. Remapper « Ramasser / interagir » dans les réglages et rejouer l'étape 2.
