# Contrat d'intégration — gisements cellulaires (Mining V0.3)

Contrat destiné à l'Asset Factory (Codex) pour produire le **premier gisement
cellulaire**. Il remplace le contrat « fragments incrustés dans une coque
permanente » de Mining V0.2, dont le playtest a montré qu'il ouvre des trous
artificiels sans réduire le volume du rocher.

Aucun asset n'est produit par ce document. Aucune animation ni fondement
d'animation n'est concerné. Côté jeu, l'architecture visée est décrite dans
`docs/MINING_CELL_DESTRUCTION.md`.

## 1. Périmètre du premier prototype

- **Pierre uniquement** (`lab_stone`) ; le fer suivra après validation.
- **12 à 20 cellules** (indicatif, ajustable avec justification).
- **Conserver l'apparence extérieure et les matériaux PBR validés de
  `stone_deposit_v02`** : la silhouette visible du rocher ne change pas, seule
  l'organisation interne devient cellulaire.

## 2. Fichiers livrés

```
ostravon-stone-cell-deposit.glb          modèle (Base + Cell_NN)
ostravon-stone-cell-deposit.manifest.json manifeste (ci-dessous)
ostravon-stone-cell-deposit.icon.png     aperçu
SHA256SUMS.txt + validation.json         empreintes et rapports
integration/assets/objects/CREDITS.md    entrées de crédits à insérer
```

Textures PBR embarquées dans le GLB (basecolor, normal, roughness) comme pour
les gisements V0.2 ; aucune dépendance externe.

## 3. Structure GLB

| Nœud | Type | Rôle |
|---|---|---|
| racine | Node3D | origine **au sol** (`y = 0`), 1 unité = 1 m |
| `Base` | MeshInstance3D | **base résiduelle de gravats**, toujours visible |
| `Cell_01` … `Cell_NN` | MeshInstance3D | cellules volumétriques exploitables |

- Une cellule = un seul maillage, **fermé** (volume étanche, faces de coupe
  comprises) : retirer une cellule ne doit jamais laisser voir l'intérieur d'une
  autre.
- Aucune collision dans la hiérarchie visuelle (comme en V0.2).
- Aucun enfant sous une cellule.

## 4. Nommage et identifiants

- Fichiers : `ostravon-<ressource>-cell-deposit.*`, minuscules, tirets, ASCII.
- Cellules : `Cell_01` … `Cell_NN`, **identifiant stable** attribué à la
  production, jamais réattribué ni renuméroté.
- `NN` = nombre de cellules, sur deux chiffres ; l'ordre du manifeste est
  l'ordre de référence.

## 5. Géométrie volumétrique

- Les cellules couvrent l'ensemble du volume exploitable (partition du volume,
  type Voronoi / Cell Fracture), sans vide ni recouvrement significatif.
- Volumes **irréguliers** mais comparables : éviter un mélange de très grandes
  et de très petites cellules.
- Chaque cellule est atteignable à un moment du creusement : pas de cellule
  entièrement enterrée sans voisine extérieure.
- Aucune pièce flottante : chaque cellule reste en contact avec au moins une
  cellule voisine ou avec la base.

## 6. Pivots, surfaces internes, matériaux

- Pivot de cellule = **centre de sa géométrie** (comme les fragments V0.2).
- Dimensions de cellule ≤ 0,60 m, pour rester cohérent avec la ressource
  ramassable.
- Surfaces internes (faces de coupe) texturées et cohérentes avec le matériau
  extérieur ; pas de face blanche ni inversée.
- Un seul matériau PBR « Export PBR » pour tout le modèle, atlas 2048×1024
  (basecolor, normal, roughness), comme `stone_deposit_v02`.

## 7. Collisions convexes simplifiées

- **Une enveloppe convexe par cellule** (idéalement 8 à 24 sommets), fournie
  dans le manifeste (centre, taille, ou sommets) — pas dans le GLB.
- Les enveloppes couvrent la silhouette de la cellule sans la dépasser
  sensiblement.
- La base résiduelle possède la sienne.
- Le jeu instancie ces formes et les retire avec la cellule correspondante.

## 8. Manifeste

```json
{
  "schema_version": 1,
  "asset_id": "ostravon-stone-cell-deposit",
  "pickup_catalogue_id": "lab_stone",
  "strikes_per_cell": 1,
  "cells": [
    {
      "id": "Cell_01",
      "pivot_godot_m": [0.0, 0.0, 0.0],
      "dimensions_godot_m": [0.0, 0.0, 0.0],
      "neighbours": ["Cell_02", "Cell_05"],
      "exposed": true,
      "collision": { "kind": "box", "center": [0,0,0], "size": [0,0,0] }
    }
  ],
  "residual_base": {
    "node": "Base",
    "collision": { "kind": "box", "center": [0,0,0], "size": [0,0,0] }
  },
  "counts": { "cells": 16, "exposed_at_start": 7 }
}
```

- `neighbours` : cellules adjacentes (partageant une face) — nécessaire à
  l'exposition progressive.
- `exposed` : cellule visible depuis l'extérieur à l'état initial.
- `strikes_per_cell` : résistance du matériau (1 pour la pierre, 3 prévu pour le
  fer) ; le jeu reste configurateur et peut l'outrepasser.

## 9. Correspondance cellule / réserve / ressources

| Élément | Régle |
|---|---|
| Réserve du gisement | = nombre de cellules exploitables (`NN`) |
| Cellule détachée | −1 à la réserve |
| Ressource produite | **1 objet ramassable par cellule exploitée** (`lab_stone`) |
| Taille de la ressource | **indépendante** de la taille de la cellule |
| Ramassage | seul moment où l'inventaire est crédité |
| Épuisement | plus aucune cellule ; seule `Base` (gravats) subsiste, inexploitable |

## 10. Critères de validation

**Blender**
- Chaque cellule : un seul maillage fermé, volume > 0, pivot au centre.
- Pas d'intersection non adjacente entre cellules ; partition du volume vérifiée.
- Normales cohérentes, UVs complètes, un seul matériau.
- Comptages et empreintes dans `validation.json` ; `SHA256SUMS.txt` complet.

**Godot 4.7.2**
- Import headless sans erreur ; racine au sol (`y_min = 0`).
- `Cell_01…Cell_NN` présents, un maillage chacun, aucun enfant collision.
- Détachement : la cellule disparaît, les voisines deviennent exposées,
  l'identifiant et le transform global sont conservés.
- Reset : toutes les cellules reviennent (comportement validé en V0.2).
- Le GLB livré et son manifeste passent le contrôle de conformité du jeu.

## 11. Hors contrat

Fracture dynamique en temps réel, moteur voxel, simulation structurelle,
nouveaux minerais, pureté, nouveaux outils, sons et particules, animations.
