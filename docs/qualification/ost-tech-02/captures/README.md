# Captures — OST-TECH-02

Toutes les captures ont été produites dans le worktree isolé le 20 décembre 2026. Les images Blender sont des rendus Cycles 1024 × 768 (32 samples, CPU) ; les images Godot sont des captures du viewport 1280 × 720 en Forward+ (Vulkan, RTX 5070, lumière naturelle de la scène de comparaison).

## 1. Blender — variante A (`variant_a/`)

| Fichier | Contenu |
| --- | --- |
| `hero.png` | Vue 3/4 d'ensemble de la passerelle (platelage, garde-corps, contreventements, contrefiches, ferrures). |
| `detail.png` | Gros plan sur l'assemblage poutre/poteau, les abouts de planches, le collier métallique et les vis. |
| `foot.png` | Vue plus basse montrant les contreventements en X, les pieds de poteaux et les assemblages. |
| `render_manifest.json` | Source `.blend`, caméras et temps de rendu. |

## 2. Blender — variante B (`variant_b/`)

Mêmes trois vues, même éclairage, mêmes caméras. **Les images sont identiques au pixel près à celles de A** (contrôle `ImageChops.difference` : boîte nulle, extrema `(0,0)` sur R, V, B). Voir `comparaison/comparison_manifest.json`.

## 3. MCP — captures `look` (`mcp/`)

| Fichier | Appel | Contenu |
| --- | --- | --- |
| `look_camera_rendered.png` | `look` mode `camera`, shading `rendered`, 768 px, 2,12 s | Rendu rapide de la caméra `CameraHero` de la session Blender vivante (variante B). |
| `look_angles_material.png` | `look` mode `angles`, cible `BridgeBay`, shading `material`, 4 vues, 640 px, 0,30 s | Planche front / right / top / three_quarter pour inspection interactive. |

## 4. Blender Skills — planche QA (`skills/`)

| Fichier | Contenu |
| --- | --- |
| `qa_sheet_variant_b.png` | Planche 2×2 générée par `review_shots` (mode matériau, 512 px, 4 vues) sur le `.blend` de la variante B. |
| `qa_sheet_variant_b_front.png`, `_right.png`, `_top.png`, `_three_quarter.png` | Vues individuelles. |

## 5. Godot — scène de comparaison (`godot/`)

| Fichier | Caméra | Contenu |
| --- | --- | --- |
| `01_overview_ab.png` | `overview_ab` | Vue générale : **B à gauche** (MCP + Skills) et **A à droite** (Python headless), même plateforme, même lumière naturelle. |
| `02_detail_a.png` | `detail_a` | Détail A : platelage, abouts de planches, collier, poutre, poteau, contreventement. |
| `03_detail_b.png` | `detail_b` | Détail B symétrique (côté opposé), même qualité et mêmes matériaux. |
| `04_slope_three_quarter.png` | `slope_three_quarter` | Composition sur terrain en pente (7,8°) : 3 travées **A/B/A**, poteaux doublés aux frontières, 8 semelles de hauteurs variables, 2 paliers B.2 à fleur de platelage. |
| `05_slope_first_person.png` | `slope_first_person` | Vue rapprochée en première personne à hauteur d'œil (1,65 m au-dessus du platelage), le long de la passerelle. |
| `06_slope_top_down.png` | `slope_top_down` | Vue de dessus : alignement à la trame 2,00 m, continuité des platelages, paliers B.2 aux deux extrémités. |

## 6. Comparaison côte à côte (`comparaison/`)

| Fichier | Contenu |
| --- | --- |
| `blender_hero_a_vs_b.png` | Planche A (gauche) / B (droite) à partir des rendus hero Blender ; légende « pixels identiques ». |
| `godot_detail_a_vs_b.png` | Planche A / B à partir des détails Godot `02_detail_a.png` et `03_detail_b.png`. |
| `comparison_manifest.json` | Chemins, tailles et résultat du contrôle pixel à pixel. |
