# Environnement E0.1

Prototype d'environnement 3D du Movement Lab : bibliothèque de matériaux PBR, textures CC0, ciel et éclairage naturel. La carte de test d'origine reste inchangée ; une variante visuelle est ajoutée à côté.

## Scènes

| Scène | Rôle |
| --- | --- |
| `labs/movement_lab/movement_lab.tscn` | Carte de test d'origine, scène principale du projet. Inchangée. |
| `labs/movement_lab/movement_lab_environment.tscn` | Variante E0.1 : instancie la carte d'origine et applique la bibliothèque de matériaux et le nouvel environnement. |

La variante n'édite pas la géométrie : `labs/movement_lab/environment_overlay.gd` assigne les matériaux via `material_override` et remplace la ressource du `WorldEnvironment`. Les dimensions des CSG, leurs collisions, les scripts du joueur et les parcours restent ceux de la scène d'origine. Le test `tests/environment_lab_test.gd` vérifie cette préservation nœud par nœud.

Pour ouvrir la variante : la sélectionner dans Godot, ou lancer `godot --path . res://labs/movement_lab/movement_lab_environment.tscn`. La scène principale du projet reste `movement_lab.tscn` : le lancement F5 ne change pas.

## Bibliothèque de matériaux

Les matériaux réutilisables sont dans `assets/materials/`. Chacun est un `StandardMaterial3D` avec albédo, normale, rugosité et, quand disponible, métallicité et occlusion ambiante. La projection triplanaire est activée pour les CSG, qui n'ont pas d'UV exploitables ; l'échelle est exprimée en unités du monde (une unité Godot = un mètre).

| Matériau | Fichier | Usage dans la variante | Échelle triplanaire |
| --- | --- | --- | --- |
| Béton | `concrete.tres` | Sol principal, marches, piliers | 0,25 (répétition tous les 4 m) |
| Métal | `metal.tres` | Obstacles, plateformes, couloirs, parcours | 0,50 (2 m) |
| Métal rouillé | `metal_rusty.tres` | Rampes, passages bas, parcours de franchissement | 0,40 (2,5 m) |
| Asphalte | `asphalt.tres` | Zones de test, pistes de glissade et de course | 0,20 (5 m) |
| Terre | `dirt.tres` | Zone des rampes | 0,25 (4 m) |
| Herbe | `grass.tres` | Zone de mouvement libre | 0,30 (3,3 m) |
| Accent d'apparition | `spawn_pad.tres` | Point d'apparition, émission cyan | 0,50 (2 m) |

Le mapping couleur d'espace réservé → matériau et les exceptions par chemin sont dans `environment_overlay.gd`. Pour un nouvel élément, réutiliser un matériau existant ou ajouter un `.tres` puis une entrée dans le mapping.

## Textures

Textures 1K (1024 × 1024, JPG) téléchargées le 6 décembre 2026 depuis [ambientCG](https://ambientcg.com/). Les archives ZIP originales ne sont pas versionnées ; elles peuvent être retéléchargées depuis les fiches ci-dessous. Seules les cartes utilisées sont conservées dans `assets/textures/<matériau>/`.

| Matériau | Asset ambientCG | Cartes conservées | Source |
| --- | --- | --- | --- |
| Béton | Concrete034 | Color, NormalGL, Roughness | <https://ambientcg.com/view?id=Concrete034> |
| Métal | Metal032 | Color, NormalGL, Roughness, Metalness | <https://ambientcg.com/view?id=Metal032> |
| Métal rouillé | Metal027 | Color, NormalGL, Roughness, Metalness | <https://ambientcg.com/view?id=Metal027> |
| Asphalte | Asphalt033 | Color, NormalGL, Roughness, AmbientOcclusion | <https://ambientcg.com/view?id=Asphalt033> |
| Terre | Ground037 | Color, NormalGL, Roughness, AmbientOcclusion | <https://ambientcg.com/view?id=Ground037> |
| Herbe | Grass004 | Color, NormalGL, Roughness, AmbientOcclusion | <https://ambientcg.com/view?id=Grass004> |

Les assets ambientCG sont publiés sous [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/) : aucune attribution n'est exigée, elle est conservée ici pour la traçabilité. Les noms `NormalGL` correspondent à la convention OpenGL attendue par Godot.

## Ciel et éclairage

`assets/environments/daylight_sky.tres` et `daylight_environment.tres` remplacent le ciel procédural minimal de la carte de test.

- Ciel procédural bleu, horizon clair et disque solaire resserré.
- Soleil orienté `(-46°, -28°, 0°)`, couleur légèrement chaude (`#FFEDD1`), énergie 1,15.
- Ombres activées, quatre splits, distance limitée à 150 m pour la carte de 100 m.
- Lumière ambiante issue du ciel, tonemapping AgX, SSAO, glow discret, brouillard léger et ajustement de contraste.

La lumière du soleil et l'environnement sont appliqués par le même overlay, sans modifier la scène d'origine.

## Vérifications

```powershell
godot --headless --path . --editor --import
godot --headless --path . --fixed-fps 60 --script res://tests/environment_lab_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/environment_benchmark.gd
```

Le test E0.1 vérifie la présence de tous les nœuds d'origine, la taille et la position de chaque CSG, la conservation des collisions, l'absence de modification des matériaux du joueur, l'application des sept matériaux et le remplacement du ciel. Il passe 121 vérifications sous Godot 4.7.2.

Le benchmark compare la structure des deux scènes sous le renderer headless (mesures indicatives, cache chaud variable) :

```text
Original:    load 55.5 ms | instantiate 3.9 ms | nodes 228 | geometry 62 | CSG 40 (39 collisions) | effective materials 10 | shadow lights 1 | SSAO false | glow false | fog false
Environment: load 229.5 ms | instantiate 0.8 ms | nodes 230 | geometry 62 | CSG 40 (39 collisions) | effective materials 8 | shadow lights 1 | SSAO true | glow true | fog true
```

Le surcoût de chargement vient des textures et des ressources de matériaux ; la géométrie et les collisions sont identiques, et le nombre de matériaux effectifs diminue grâce au partage. Le coût GPU du triplanaire, du SSAO et des ombres n'est pas mesurable en headless : les FPS et la qualité visuelle se valident dans l'éditeur avec Forward+.

## Limites connues

- Validation visuelle et FPS à faire sur la machine graphique ; le benchmark headless ne mesure pas le rendu.
- Textures 1K uniquement. Passer en 2K consiste à remplacer les JPG dans `assets/textures/<matériau>/` et à réimporter.
- Le triplanaire coûte plus cher qu'un UV classique ; le limiter aux surfaces qui en ont besoin lors d'un passage sur mobile.
- La variante est un laboratoire indépendant : ni le HUD, ni les réglages F1 ne changent.
