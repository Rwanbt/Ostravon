# Tableau comparatif des cycles — OST-TECH-04

| Indicateur | Cycle 0 (original OST-TECH-02 A) | Cycle 1 (bois/UV/vieillissement) | Cycle 2 (ferrures + fer OST-TECH-02) | Cycle 3 (fer procédural + usure de chant) |
| --- | --- | --- | --- | --- |
| Décision | Référence | **Accepté** | **Rejeté** (tartan observé) | **Accepté — meilleur** |
| Triangles | 5 088 | 5 088 | 6 912 | 6 912 |
| Sommets | 2 732 | 2 732 | 3 780 | 3 780 |
| Matériaux | 5 | 7 | 7 | 7 |
| Images uniques | 20 | 24 | 24 | 24 |
| GLB (octets) | 2 626 864 | 3 584 520 | 3 687 368 | 3 697 348 |
| Poids vs C0 | — | +36,5 % | +40,4 % | +40,7 % |
| Bbox Godot (m) | 2,000 × 2,500 × 2,000 | 2,000 × 2,500 × 2,000 | 2,000 × 2,500 × 2,000 | 2,000 × 2,500 × 2,000 |
| Ancres / composants / collisions | 14 / 7 / 7 boîtes | idem | idem | idem |
| Validation Godot | (OST-TECH-02 96/0) | 91/0 (test QL) | 91/0 | 91/0 |
| Build Blender (s) | 0,67 | 1,91 | 0,77 | 0,80 |
| ms/image Godot (90 images) | 3,333 | n/m | n/m | 3,332 |
| Note pondérée interne | 5,40 | 6,65 | 6,14 | 7,14 |

## Matériaux par cycle

| Rôle | Source / dérivation | C0 | C1 | C2 | C3 |
| --- | --- | --- | --- | --- | --- |
| Structure | `b2_pine_smoked` (B.2, existant) | oui | oui | oui | oui |
| Platelage/lisses | `b2_pine_worn` (B.2, existant) | oui | oui | oui | oui |
| Platelage exposé | `b2_pine_silver` (dérivé : désaturation 50 %, gain 1,30, rugosité +0,07) | — | oui | oui | oui |
| Pieds humides | `b2_pine_damp` (dérivé : gain 0,80, teinte verdâtre, rugosité +0,09) | — | oui | oui | oui |
| Abouts | `b2_end_grain` 0,24 m | oui | — | — | — |
| Abouts assombris | `b2_end_grain_dark` (dérivé, tuile 0,13 m) | — | oui | oui | oui |
| Écorce | `b2_bark` (B.2, existant) | oui | oui | oui | oui |
| Fer | `iron_forged` (OST-TECH-02) | oui | — | — | — |
| Fer dérivé | `iron_forged_v2` (étalonnage du fer OST-TECH-02, tuile 0,32 m) | — | oui | oui (tartan) | — |
| Fer procédural | `iron_forged_v3` (bruit FFT déterministe, seed 20261221, 256 px, tuile 0,28 m) | — | — | — | oui |

## Modifications par cycle (reproductibles)

- **C1** : rôles de planches `(WORN, PINE, WORN, SILVER×5, WORN, PINE, WORN, SILVER)`, `uv_scale` 0,86–1,16 et `flip_v` par planche (seed 23100+i×31), lisses hautes et faces exposées des poutres en `SILVER`, 0,50 m inférieurs des poteaux en `DAMP`.
- **C2** : ferrures ajoutées dans `Ironwork` : 8 sangles de poutres (0,058 × 0,242 m, 2 boulons), 8 sangles de lisse haute (0,050 × 0,116 m, 2 boulons), 4 pattes de contrefiche (0,055 × 0,085 m, 1 boulon) ; `iron_forged_v2`, métallicité 0,55.
- **C3** : `iron_forged_v3` (baseColor/roughness/normal/ao procéduraux), chanfrein planche 7,5 mm, arêtes supérieures de planches en `SILVER`, chanfrein poteau 16 mm.
