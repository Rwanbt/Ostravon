# Environnement E0.2

Variante visuelle indépendante du Movement Lab, orientée démonstration industrielle. E0.1 reste intact.

## Scène à ouvrir

Projet Godot : `prototypes/fps-sandbox/project.godot`

```text
res://labs/movement_lab/movement_lab_environment_e02.tscn
```

Cette scène instancie la carte d'origine, applique la bibliothèque de matériaux E0.2 et ajoute la zone industrielle de démonstration dans le coin sud-ouest. La scène principale du projet n'est pas modifiée.

## Contenu

| Élément | Emplacement |
| --- | --- |
| Variante E0.2 | `labs/movement_lab/movement_lab_environment_e02.tscn` |
| Overlay matériaux, HDRI, qualité | `labs/movement_lab/environment_e02_overlay.gd` |
| Zone industrielle | `labs/environment_showcase/industrial_showcase_e02.tscn` |
| Générateur de la zone | `tools/build_industrial_showcase_e02.gd` |
| Outil de capture | `tools/capture_environment.gd` |
| Kit de ressources E0.2 | `assets/environment/` |
| Captures de travail | `docs/captures/` |

La zone industrielle comprend un sol déformé avec mélange béton/asphalte/terre à l'échelle du monde, des murs et clôtures, un conteneur, un portique, des caisses, barils, barrières, rochers, herbes 3D, ferns et buissons, des conduites et une lampe.

## Commandes

| Touche | Qualité |
| --- | --- |
| F6 | Bas : sans SSAO ni glow, 2 splits d'ombre, 60 m, sans MSAA, échelle 3D 0.8 |
| F7 | Moyen : SSAO, sans glow, 4 splits, 100 m, MSAA 2× |
| F8 | Élevé : SSAO, glow léger, 4 splits, 150 m, MSAA 4× |

Ces presets ne changent ni les textures, ni les LOD, ni les règles de jeu.

## Ressources et licences

Textures 1K/2K : [ambientCG](https://ambientcg.com/) (Concrete034, Concrete049, Asphalt033, Asphalt031, Metal027, Metal032, PaintedMetal004, CorrugatedSteel005, Gravel043), sous [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

HDRI et modèles 3D : [Poly Haven](https://polyhaven.com/) (HDRI `industrial_sunset_02_puresky` ; modèles barrière béton, caisses bois et militaire, baril, conteneur plastique, rochers, herbe, fern, buisson, conduites, lampadaire, bac à plantes), sous CC0.

Les fichiers CAO/GLTF d'origine, les ZIP téléchargés et les captures intermédiaires ne sont pas des ressources du jeu.

## Vérifications

- Import Godot 4.7.2 : OK.
- Lancement headless de la scène E0.2 avec `--quit-after 10` : code 0, aucune erreur de script.
- Les suites E0.1 existantes (`environment_lab_test.gd`, 121 vérifications) n'ont pas été modifiées.
- Les captures comparatives sous Forward+ ont servi aux itérations visuelles ; elles ne valident ni les FPS ni le rendu final.

## Limitations restantes

- Rendu encore au niveau prototype : géométrie simple, végétation éparse, textures principalement 1K (quatre jeux 2K), pas de LOD ni d'occlusion culling.
- Le soleil directionnel n'est pas aligné sur le disque solaire du HDRI ; les murs ferment la zone et masquent souvent le ciel.
- Le raccord du sol de démonstration avec le terrain d'origine reste visible (bord rectangulaire).
- Aucun test automatisé propre à E0.2 ; validation visuelle et FPS réels sur la machine graphique à faire dans l'éditeur.
- Aucun commit ni push effectué.
