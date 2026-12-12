# Minage — architecture Cell Destruction (proposition)

Préparation de la destruction localisée des gisements par préfracturation
volumétrique (Voronoi / Cell Fracture). **Aucune implémentation à ce stade** :
ce document fixe le modèle, les abstractions réutilisées et les limites, avant
la production du premier gisement cellulaire par l'Asset Factory.

## 1. Constat et objectif

Mining V0.2 utilise des fragments incrustés dans une coque permanente : le
retrait ouvre des trous artificiels et ne réduit pas le volume du rocher.
L'objectif est un gisement composé de **cellules volumétriques irrégulières
assemblées** qui couvrent l'ensemble du volume exploitable : retirer une
cellule réduit réellement le rocher et expose les cellules internes.

**État** : deux gisements cellulaires sont intégrés au Mining Lab.
`ostravon-stone-cell-deposit` (24 cellules, 23 exposées) et
`ostravon-fer-cellulaire-v01` (23 cellules, 20 exposées) partagent le même
système : cellules, collisions convexes, exposition et voisinage lus dans le
manifeste. Le gisement de pierre à écailles est conservé comme référence. Le
fer cellulaire remplace le fer à écailles dans le laboratoire et conserve sa
résistance de 3 coups par cellule.

## 2. Inspiration : la destruction localisée du bûcheronnage

`systems/harvesting/trunk_damage_grid.gd` porte déjà le motif utile : des
cellules stables, des dégâts accumulés **par cellule**, une progression
localisée, un agrégat qui déclenche l'événement global, et une géométrie
reconstruite à partir de l'état. Le minage en reprend la logique, avec des
cellules volumétriques au lieu d'une grille cylindrique.

## 3. Modèle de données

```
HarvestCell
  cell_id            : String   — stable, "Cell_01" … "Cell_NN", jamais réattribué
  center             : Vector3  — pivot, centre de la cellule (espace du gisement)
  volume             : float    — volume de référence (diagnostic uniquement)
  neighbours         : Array[String] — cellules adjacentes (manifeste)
  state              : enum { SOUND, DAMAGED, DETACHED }
  damage             : int      — coups reçus sur cette cellule

HarvestCellDeposit
  cells              : Dictionary[String, HarvestCell]
  exposed            : Array[String]  — cellules actuellement atteignables
  reserve            : int      — cellules encore exploitables
  rubble             : bool     — base résiduelle à épuisement
  strikes_per_cell   : int      — résistance du matériau (config)
```

Chaque cellule possède sa propre progression de détérioration, conservée même
si le joueur vise ailleurs. Une ressource n'est produite qu'au **détachement
définitif** ; sa quantité est indépendante du volume de la cellule.

## 4. Résolution de la cellule frappée

1. Le coup est résolu par rayon (comme aujourd'hui) contre la géométrie restante.
2. Le point d'impact désigne une cellule **exposée** : la plus proche du point
   parmi les cellules dont une face est visible depuis l'extérieur.
3. Une cellule interne non exposée n'est jamais sélectionnée, même si son
   volume est proche du point d'impact.

## 5. Retrait, exposition et silhouette

- Le détachement marque la cellule `DETACHED` : elle disparaît du rendu, la
  ressource est produite, la réserve décrémente.
- L'exposition est recalculée : une cellule devient exposée si elle partage une
  face avec une cellule retirée ou avec l'extérieur.
- La silhouette évolue donc naturellement, sans simulation structurelle.

### 5.1 Rendement d'une cellule effondrée

Une cellule qui perd tout support se détache intacte, sans avoir reçu de coup.
Elle suit la même règle que la cellule frappée : **une ressource physique par
cellule détachée, une seule fois**, quelle que soit la progression de dégâts
qu'elle avait accumulée. Le détachement décrémente la réserve une fois et le
ramassage crédite l'inventaire une fois. Aucun bonus ni malus de rendement
n'est appliqué aux cellules effondrées : ce comportement est celui du système
cellulaire commun, pas une nouvelle règle d'équilibrage.

## 6. Collisions

- Collisions convexes simplifiées par cellule restante (ou par amas contigu),
  recalculées au détachement. Objectif : collision fidèle à ce qui reste visible,
  coût constant, pas de traversée de géométrie.
- Une cellule retirée perd sa collision ; la base résiduelle de gravats garde la
  sienne pour que le joueur ne s'enfonce pas dans le sol.

## 7. État compact et déterminisme

- État sérialisable : `{ cell_id: {state, damage} }` + réserve + compteur de
  ressources. Aucun identifiant généré aléatoirement à l'exécution.
- Même impact, même configuration → même cellule sélectionnée : la résolution
  trie par distance puis par `cell_id`, pour être identique sur tous les nœuds.
- Compatible avec l'autorité serveur future (C3) : l'état tient en un petit
  paquet, la validation reste « portée + visibilité + outil + cellule exposée ».

## 8. Abstractions réutilisées (pas de réécriture)

| Existant | Rôle dans l'architecture |
|---|---|
| `HarvestDeposit` | réserve finie, outil requis, consommation |
| `HarvestTransaction.extract()` | validation et décrément atomique, aucun crédit d'inventaire |
| `TrunkDamageGrid` | motif « dégâts par cellule + agrégat + reconstruction » |
| `ResourceNode.strike_cell()/cell_state()` | API de frappe par cellule déjà en place |
| `WorldItemField` + `InventoryWorldDrops` | ressource physique ramassable, crédit unique au ramassage |
| `fragment_fall.gd` | chute et pose de la ressource |

## 9. Limites assumées

- Pas de moteur universel de destruction, pas de fracture dynamique en temps réel.
- Pas de moteur voxel, pas de simulation structurelle (pas d'effondrement calculé).
- Le risque de morceaux flottants est réduit par la règle d'exposition, pas éliminé.
- La qualité visuelle de la coupe dépend de la préfracturation de l'asset.

## 10. Étapes suivantes (après validation du contrat)

1. Produire le gisement de pierre cellulaire (Asset Factory, mission distincte).
2. Charger l'état des cellules depuis le manifeste, sans changer l'API du lab.
3. Brancher `HarvestCellDeposit` sur `HarvestDeposit` (réserve = cellules).
4. Vérifier déterminisme et coût de recalcul des collisions.
