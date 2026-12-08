# Inventaire V3 — boucle monde

Ramasser et déposer des objets dans le Movement Lab, sans refonte de l'interface
V2 et sans assets définitifs.

## Boucle jouable

- Trois objets de démonstration apparaissent près du spawn : bandage ×5 (id 1001),
  munitions ×24 (id 1002), bois ×4 (id 1003). Chaque pile porte son identité et sa
  quantité, affichées au-dessus d'un volume provisoire.
- Viser un objet avec le réticule affiche « `E` Ramasser … ». La touche est
  remappable dans Réglages → Interface → « Ramasser / interagir » (manette :
  bouton 3).
- `E` ramasse la pile visée si elle tient : emplacement libre prioritaire, sinon
  fusion dans une pile compatible avec assez de place, sinon refus. Un refus ne
  modifie ni le sac ni le monde.
- `Tab` ouvre le panneau V2. Glisser une pile **hors du panneau** la dépose au sol
  dans la direction du regard ; si le regard est horizontal, un point au sol
  devant le joueur est essayé. Un dépôt invalide laisse la pile dans le sac.
- L'objet déposé est immédiatement ramassable : identité et quantité sont
  conservées, sans perte ni duplication.

## Autorité et état

- `InventoryWorldDrops` (`systems/inventory/inventory_world_drops.gd`) est l'état
  autoritatif : il possède les piles du monde et exécute les transferts via
  `InventoryContainer.transfer_to` / `transfer_group_to`, donc atomiquement.
- `WorldItemField` (`systems/inventory/world_item_field.gd`) est une vue et une
  surface de requêtes : validation du placement (portée 2,5 m, sol à normale
  ≥ 0,95, dégagement 0,025 m, exclusion de l'acteur), affichage provisoire,
  raycast du réticule. Il ne décide jamais de l'état.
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
- `tests/inventory_v2_test.gd` : contrat de l'interface V2, inchangé.

## Limites

- Objets et silhouettes provisoires ; aucun asset définitif.
- Un seul joueur local ; pas de réplication réseau ni de résolution de conflit.
- Les sacs de butin groupés existent dans le modèle mais ne sont pas exposés
  dans l'interface.
- Le dépôt vise le sol devant le regard : pas encore de prévisualisation fantôme
  ni de rotation d'objet.
- Le HUD et le panneau restent ceux de la V2 ; la V3 n'ajoute que la boucle monde.

## Playtest

1. Lancer `labs/movement_lab/movement_lab.tscn`.
2. Viser un des trois objets, vérifier le prompt, ramasser avec `E`.
3. Ouvrir `Tab`, sélectionner l'objet ramassé, le glisser hors du panneau.
4. Fermer `Tab`, viser l'objet déposé, le ramasser de nouveau.
5. Remplir le sac puis tenter de ramasser : le refus doit laisser l'objet au sol.
6. Remapper « Ramasser / interagir » dans les réglages et rejouer l'étape 2.
