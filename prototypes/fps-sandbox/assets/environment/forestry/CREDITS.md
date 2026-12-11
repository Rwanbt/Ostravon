# Crédits — forêt de bûcheronnage

Les six GLB de ce dossier proviennent du kit local `harvest-construction-v01`
de l'Asset Factory d'Ostravon (décembre 2026). La géométrie du pin a été
construite dans Blender par le script du kit, sans maillage tiers redistribué :
seules les sorties générées sont versionnées ici.

## Fichiers

| Fichier du dépôt | Production Asset Factory | SHA-256 |
|---|---|---|
| `ostravon-pine-intact.glb` | `harvest-construction-v01` | `D67A84A7F77D9F16A544DA07EB63C6FA04BD8949D81FADB2A9F6C7279B7E4A49` |
| `ostravon-pine-notch-mid.glb` | `harvest-construction-v01` | `24BC7B0DADE65B8418AEBFFBCD04217701775AEC2DDA822E917510A3341C2F0E` |
| `ostravon-pine-notch-advanced.glb` | `harvest-construction-v01` | `223A3D66FF16C661A0475AA0441256E76706FD83B110FC54609C1768FDEBC6DA` |
| `ostravon-pine-stump.glb` | `harvest-construction-v01` | `8A568E25ECAD1AE51CD38F305FC58C21CB45E9F94082B879246BA7AC9E195872` |
| `ostravon-pine-falling.glb` | `harvest-construction-v01` | `6AD12DF9325F3642748465D6C4CC084F1220CC5FAB5860D5D0EBDBC72316F10E` |
| `ostravon-pine-log.glb` | `harvest-construction-v01` | `5AB5B42D0FD120EEF51D053E39A59EF8B4B1DB84D687DBA98A1958A506922596` |

Empreintes vérifiées le 11 décembre 2026 : les six fichiers du dépôt sont
identiques aux exports de `Asset-Factory/exports/harvest-construction-v01`.

## Textures

- Écorce `Bark014` et roche `Rock063` : bibliothèque ambientCG, **CC0**.
  [Bark014](https://ambientcg.com/view?id=Bark014) ·
  [Rock063](https://ambientcg.com/view?id=Rock063)
- Diffuse et opacité des brindilles du pin : `Pine Tree 01`, Poly Haven,
  **CC0**, recadrées sur la silhouette principale.
  [Pine Tree 01](https://polyhaven.com/a/pine_tree_01) ·
  [Licence Poly Haven](https://polyhaven.com/license)
- Grain du bois : généré localement par le script Blender du kit.

## Validation

`validation.json` du kit enregistre un import headless sous Godot 4.7.2,
zéro triangle dégénéré et `gameplay_tested: false`. La physique de chute, le
portage et les collisions restent à valider en jeu.
