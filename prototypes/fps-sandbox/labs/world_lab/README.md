# World Lab — V0.1

Carte jouable de 512 × 512 m générée de façon déterministe, explorable avec le
contrôleur FPS existant. Ce lab valide une chaîne complète « relief → chemins →
végétation → gisements → jouabilité » avant toute intégration au jeu.

## Livrable

- Scène éditable : `labs/world_lab/world_lab.tscn`
- Générateur hors ligne : `labs/world_lab/world_lab_generator.gd`
- Manifeste de placement : `labs/world_lab/placement_manifest.json`
- Vues de contrôle : `labs/world_lab/captures/`
- Mesures : `labs/world_lab/benchmark.json`
- Rapport de validation : `labs/world_lab/validation.json`

## Régénérer

```powershell
$godot = "C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$proj  = "<worktree>\prototypes\fps-sandbox"

& $godot --headless --path $proj --script res://labs/world_lab/world_lab_generator.gd
& $godot --headless --path $proj --script res://tools/world_lab/validate.gd
& $godot --path $proj --script res://tools/world_lab/capture.gd
```

Le générateur écrit la scène, le manifeste et les ressources de terrain. Il est
déterministe : deux exécutions avec la même graine produisent un manifeste
identique au bit près (la scène diffère uniquement par les `unique_id` que Godot
attribue aux nœuds qu'il instancie).

## Structure

| Fichier | Rôle |
|---|---|
| `world_lab_layout.gd` | Graine, zones, comptes, règles de placement, tracés. Source unique des règles. |
| `world_lab_terrain.gd` | Champ de hauteur déterministe, maillage, collision, couleurs, profil des chemins. |
| `world_lab_generator.gd` | Construction hors ligne de la scène et du manifeste. |
| `world_lab.gd` | Exécution : hérite de `labs/harvesting_lab/mining_lab.gd` et n'ajoute que le spawn des gisements depuis le manifeste. |
| `tools/world_lab/validate.gd` | Vérification physique et règles, sans intervention humaine. |
| `tools/world_lab/capture.gd` | Six vues PNG + mesures de performance. |

## Règles de génération

- Graine : `20261212` (constante `Layout.SEED`).
- Maillage : grille 385 × 385 sur 512 m (pas d'environ 1,33 m).
- Zones nivelées : apparition (r 11), clairière (r 24, cœur 0,65), rocheux (+6 m),
  fer (+3 m). Les zones sont appliquées dans l'ordre, la dernière gagne dans son
  cœur plat.
- Chemins : polylignes de 2,2 m de demi-largeur, profil échantillonné tous les 2 m
  puis lissé (40 passes) et épinglé aux extrémités, dépression de 6 cm. La pente
  maximale mesurée reste sous 0,32 (environ 18°).
- Placements : rejet par pente, distance aux chemins, distance aux zones
  (apparition, clairière, refuge), distance au rocheux pour les pins, et
  espacement minimal entre placements. Les règles de marge de chemin vivent dans
  `Layout.PATH_MARGIN`, partagées par le générateur et le validateur.
- Comptes V0.1 : 160 pins décoratifs, 36 pierres décoratives, 4 gisements de
  pierre récoltables, 8 gisements de fer récoltables (12 gisements au total).
- Chaque placement porte une rotation Y et une échelle variables. Les gisements
  décoratifs et récoltables partagent le même manifeste : seul le drapeau
  `harvestable` distingue une ressource réelle d'un décor.

## Distinction décor / ressource

- Les pins et les pierres décoratives sont des nœuds de scène statiques.
- Les gisements récoltables ne sont pas dans la scène : `world_lab.gd` les
  instancie au démarrage depuis `placement_manifest.json`, en réutilisant
  `resource_node.gd` et le contrat du Mining Lab (24 cellules / 1 coup pour la
  pierre, 23 cellules / 3 coups pour le fer).

## Mesures (RTX 5070, D3D12, Forward+, 1280 × 720, vsync désactivée)

| Vue | FPS moyen | p95 frame |
|---|---|---|
| 01_spawn_path | 302,3 | 3,42 ms |
| 02_clearing_refuge | 303,6 | 3,40 ms |
| 03_refuge_close | 303,8 | 3,41 ms |
| 04_forest_inside | 302,7 | 3,41 ms |
| 05_forest_aerial | 302,7 | 3,46 ms |
| 06_rocky_iron | 302,5 | 3,43 ms |

Chargement de la scène : environ 1,4 s. RAM 185 Mo, VRAM 431 Mo, 450 à 515 draw
calls, 2,8 à 6,1 M de primitives selon la vue. Génération hors ligne : environ
33 s.

Le plafond de 300 FPS vient du moteur de rendu, pas de la carte : les mesures
montrent surtout une marge très large. Une densité supérieure (160 pins au lieu
de 20) n'a pas dégradé la frame ; `labs/world_lab/baseline_density20/` conserve
les captures et mesures de la version à 20 pins pour comparaison.

## Limites connues

- Terrain natif Godot, pas Terrain3D : voir la section suivante.
- Une seule tuile de 512 m, sans LOD ni streaming ; la carte est chargée d'un
  bloc.
- Pas de texture de sol issue d'un asset : le détail vient d'un bruit généré en
  triplanaire.
- Le refuge est un assemblage de boîtes, sans intérieur détaillé.
- L'interaction de minage n'est pas simulée par les tests automatiques : le
  validateur vérifie la présence, la configuration et l'ancrage des gisements,
  la frappe réelle reste à valider à la main.
- Les pins sont des instances uniques (160 modèles), sans MultiMesh.

## Terrain3D et ProtonScatter

- **Terrain3D v1.1.0** (MIT, Cory Petkovsek & Roope Palmroos, publié le
  2026-10-30) est installé dans `addons/terrain_3d` et le plugin est activé dans
  `project.godot`. Le chargement de la classe a été vérifié sous Godot 4.7.2
  (`tools/world_lab/terrain3d_probe.gd`). Il n'est **pas** utilisé pour la V0.1 :
  le relief natif évite de bloquer la première livraison sur un workflow
  d'éditeur.
- **ProtonScatter** (MIT, HungryProton) n'est pas installé. La dernière release
  publiée est `4.0` (2023, Godot 4.0–4.2) ; la branche `main` déclare `4.2.0` et
  a été mise à jour le 2026-09-27, sans validation en moteur. Non utilisé : le
  placement déterministe du lab tient en quelques dizaines de lignes et produit
  un manifeste versionnable.
