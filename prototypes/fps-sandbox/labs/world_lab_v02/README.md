# World Lab V0.2 — Terrain3D, végétation et abattage
Variante expérimentale de la carte V0.1. Même relief, même layout, même refuge,
mais un terrain Terrain3D réel, des matériaux PBR, une végétation en bosquets
avec trois silhouettes, et l'abattage d'arbres rétabli.

- Scène : `labs/world_lab_v02/world_lab_v02.tscn`
- Générateur : `labs/world_lab_v02/world_lab_v02_generator.gd`
- Manifeste : `labs/world_lab_v02/placement_manifest_v02.json`
- Mesures : `labs/world_lab_v02/benchmark.json`
- Validation : `labs/world_lab_v02/validation.json`
- Captures : `labs/world_lab_v02/captures/`

## Référence consolidée — Terrain3D et `tree-v1`

Ce World Lab est la référence de recette du bûcheronnage. Ouvrir directement
`res://labs/world_lab_v02/world_lab_v02.tscn`. Le projet ouvre son menu principal
par défaut. Équiper la hache avec **9**, puis suivre le texte sous le viseur.

| Pin récoltable | Exemple | Position X / Z en mètres | Bande de coupe sur pied |
|---|---|---|---|
| Pin historique | `timber_001` | 30,1 / 64,0 | 0 à 2,40 m |
| Pin élancé | `timber_002` | 20,1 / 23,4 | 0 à 2,40 m |
| Pin trapu | `timber_003` | 48,4 / 37,3 | 0 à 1,15 m |

À la chute, attendre que le tronc se stabilise. Viser sa partie basse près de
l’extrémité qui était reliée à la souche, puis cliquer une fois quand le HUD
propose de débiter. Viser ensuite la grume détachée et appuyer sur **E**.
Le sac reçoit une unité de bois et le reste du tronc reste en place. La
découpe récupérable supplémentaire du fût et son transport physique sont hors
de la boucle implémentée ici.

Le correctif d’entrée du World Lab est conservé. Le HUD, la frappe et le
ramassage partagent la portée de 2,5 m et la vérification de ligne de vue.
La marge historique de 1,2 m reste limitée au pin d’origine. Les deux
variantes respectent les bandes de leur manifeste. Le contrat, les modèles
et leur provenance sont décrits dans [le contrat](../../docs/TREE_CONTRACT.md)
et [les crédits](../../assets/environment/forestry/CREDITS.md).

La variante à cinq arbres de `Ostravon-world-lab` reste une référence historique
de `tree-v1`. Les deux états de départ, caches et index compris, sont archivés
dans le dossier local `Sauvegardes-Ostravon/worldlab-reconciliation-2026-12-12`.
Leurs empreintes et le statut Git ont été vérifiés depuis les copies.
Après recette humaine, préparer un diff dédié à partir de cette seule
référence et faire relire les changements partagés avec Erwan.

## V0.2.1 — correction de la récolte du bois

**Cause réelle, prouvée : deux défauts cumulés, pas six.**

1. Les six arbres récoltables étaient ancrés sur le *minimum d'empreinte* (0,45 m)
   comme les pins décoratifs : ils descendaient d'environ 0,39 m sous la surface.
   La bande de coupe (0 à 2,4 m en local) se retrouvait donc sous le niveau de
   visée naturel, et un coup porté à hauteur de poitrine tombait au-dessus.
2. Quand le rayon touchait le tronc juste au-dessus de la bande,
   `_standing_impact` basculait vers `_tolerant_impact`, qui exige que le rayon
   passe à moins de 0,16 m de l'axe — impossible quand on touche l'écorce à
   0,19 m. Le coup était refusé **silencieusement**.

Preuves (`tools/world_lab_v02/diagnose_wood.gd`, chaîne complète imprimée) :
avant correction, première personne `hit=true local_y=3.34` (> 2,4) →
`strike=false`. Après correction : `local_y=1.91` → `strike=true`, `chops=1`.
Troisième personne, viseur sur le tronc : `local_y=1.61` → `chops=2`.
La même rayure était donc systématique sur les six arbres : ce n'était pas six
bugs mais une seule erreur d'ancrage et une seule règle trop stricte.

Corrections (aucune règle de récolte réécrite) :

- arbres récoltables ancrés sur le centre (`footprint 0`, `sink 0`) ;
- `HIT_CLAMP_MARGIN = 1.2` dans `physical_timber.gd` : un coup sur le tronc
  jusqu'à 1,2 m au-dessus de la bande est ramené sur la bande au lieu d'être
  rejeté. `PhysicalTimber` garde sa grille de dégâts, sa chute et sa transaction.

**Prompt** : le `Label3D` permanent du tronc (partiellement masqué par le bois)
est désactivé. Le texte passe dans le prompt HUD existant, affiché seulement
quand la hache est équipée et qu'un tronc est sous le viseur :
« Pin — N coups portés — Clic gauche pour frapper ». `F10` affiche en plus le
collider visé, l'arbre et les dégâts.

**Rochers** :

- décoratifs : `assets/objects/ostravon-rock-variant-a.glb`, icosphère bmesh
  (320 triangles, facettes plates, matériau gris), dessinée en MultiMesh — donc
  sans collision à l'origine, d'où la traversée ;
- 36 colliders boîtes ajoutés pour les rochers d'échelle ≥ 0,95 ; les 4 plus
  petits restent traversables pour ne pas payer 40 collisions ;
- minables : `ostravon-stone-cell-deposit.glb` via `ResourceNode`, système
  inchangé.

## Sauvegarde et réconciliation

- V0.1 reste intacte dans `labs/world_lab/` (aucun fichier supprimé).
- Copie de référence : `Jeux vidéo/Sauvegardes-Ostravon/worldlab-v0.1` (27 fichiers,
  manifeste identique).
- L'acquis du worktree `Ostravon-world-lab` (`feat/world-lab`) est repris :
  `physical_timber.gd` expose désormais `stock_instance_id` (défaut 2001) au lieu
  d'une constante unique. V0.2 attribue les identifiants 3101+ aux arbres de la
  carte, ce qui rend plusieurs arbres récoltables indépendants. La suite
  `world_lab_independence_test.gd` reste dans l'autre worktree ; ses conclusions
  sont reproduites ici par `tools/world_lab_v02/validate.gd` (ids uniques, états
  distincts).

## Régénérer

```powershell
$godot = "C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$proj  = "<worktree>\prototypes\fps-sandbox"

& $godot --headless --path $proj --script res://labs/world_lab_v02/world_lab_v02_generator.gd
& $godot --headless --path $proj --script res://tools/world_lab_v02/validate.gd
& $godot --path $proj --script res://tools/world_lab_v02/benchmark.gd
```

Les variantes de pins et le rocher se régénèrent avec Blender :

```powershell
blender --background --factory-startup --python tools/blender/generate_pine_variants.py
```

## Chaîne technique réellement exécutée

| Outil | Version | Licence | Usage réel | Bénéfice / limite |
|---|---|---|---|---|
| **Terrain3D** | 1.1.0 | MIT | Heightmap 512×512 à 1 m importée dans 4 régions de 256 m, 3 textures PBR, contrôle base/overlay/blend, collision `FullGame` pilotée par le joueur | LOD, textures et collisions prêts à l'emploi ; dépend d'une caméra pour construire LOD/collision |
| **Sapling** (addon Blender) | dépôt blender-addons, `main` | GPL-2.0-or-later (outil ; les maillages exportés ne sont pas contaminés) | 2 conifères (`small_pine`, `douglas_fir`), décimés à 7 k et 24 k triangles | Silhouettes réellement différentes ; feuilles en cartes simples, matériau plat |
| **Blender bmesh** | 5.3 | GPL (outil) | 1 rocher expérimental (320 triangles, pivot à la base) | Suffisant pour la variété visuelle |
| **ProtonScatter** | 4.2.0 (`main`) | MIT | Installé dans `addons/`, plugin activé ; 8 classes enregistrées, `full_rebuild()` disponible | Voir limites : non adopté |
| **Textures AmbientCG** | Ground023 / Ground037 / Rock063, 1K | CC0 | Albedo + normale du terrain | PBR naturel, 4,1 Mo au total |

### Outils non exécutés, avec preuve

- **Rock Generator** : absent de Blender 5.3 et introuvable dans le dépôt officiel
  d'addons (`add_mesh_rocks`, `object_rock_generator`, `add_mesh_rock_generator`
  répondent 404). Provenance non vérifiable → non exécuté, conformément à la
  consigne. Le rocher livré vient de bmesh, pas de cet addon.
- **Hesiod** : introuvable sur le poste et sur les dépôts publics consultés ;
  aucune exécution. La « heightmap alternative » demandée existe quand même :
  c'est le champ de hauteur V0.1 réinjecté comme heightmap Terrain3D.
- **EZ-Tree** : addon payant, aucune licence disponible sur le poste → non utilisé.

## Ce que corrige V0.2

| Point de la recette V0.1 | Correction |
|---|---|
| Rochers flottants | Ancrage sur l'**empreinte entière** : 8 échantillons autour du point d'appui, hauteur la plus basse retenue, mesurée sur Terrain3D (pas sur le champ analytique). Validation : **0 flottant sur 458 placements**. |
| Aucune diversité géométrique | 3 silhouettes de pins (original + 2 Sapling), 1 rocher procédural, 4 échelles/rotations ; répartition en 4 bosquets au lieu d'un disque uniforme. |
| Abattage impossible | 6 arbres `PhysicalTimber` récoltables, identifiants 3101+, grille de dégâts propre à chaque arbre. La hache est sur la touche **9**, le clic gauche est routé vers `PhysicalTimber.strike`. Câblage vérifié à la compilation et à l'exécution ; la frappe elle-même reste **à confirmer à la main** (voir limites). |
| Relief et textures uniformes | Terrain3D + 3 textures PBR, herbe/terre/roche pilotées par la pente et les chemins. |
| Densité et répartition peu naturelles | 380 pins en bosquets, 12 troncs au sol, 8 souches, 40 rochers. |
| Fluidité perfectible | Mesure **en déplacement** (voir ci-dessous) au lieu d'une vue fixe. |

## Mesures

Machine : NVIDIA RTX 5070, D3D12, Forward+, 1280×720, vsync désactivée.

| Vue fixe | V0.2 FPS | V0.2 p95 | V0.1 FPS | V0.1 p95 |
|---|---|---|---|---|
| 01_spawn_path | 234,0 | 4,66 ms | 302,3 | 3,42 ms |
| 02_clearing_refuge | 257,2 | 4,31 ms | 303,6 | 3,40 ms |
| 03_forest_inside | 258,6 | 4,23 ms | 302,7 | 3,41 ms |
| 04_forest_aerial | 229,5 | 4,87 ms | 302,7 | 3,46 ms |
| 05_rocky_iron | 273,1 | 4,06 ms | 302,5 | 3,43 ms |

Déplacement réel (contrôleur FPS, 2400 images, 43,2 m parcourus sur le chemin) :

| Mesure | V0.2 |
|---|---|
| FPS moyen | 244,2 |
| p50 / p95 / p99 | 4,06 / 4,51 / 4,72 ms |
| Pire image | 21,3 ms |
| Temps au sol | 97,2 % |
| RAM / VRAM | 172 Mo / 489 Mo |
| Draw calls | 461 |
| Chargement de scène | 1,49 s |

Lecture honnête : V0.2 est **plus lente en FPS** que V0.1 (244 contre 302 en
statique) parce qu'elle affiche réellement 380 arbres, 60 accessoires et un
terrain texturé là où V0.1 en affichait une vingtaine. La fluidité perçue est
meilleure : la mesure en marche montre p95 à 4,5 ms et 97 % d'images au sol,
donc pas de micro-blocage lié au streaming de chunks. Le pire pic (21 ms)
correspond à la première construction de collision Terrain3D au chargement.

## Limites connues

- **ProtonScatter** : installé et chargé (8 classes enregistrées, `full_rebuild()`
  accessible), mais son modèle d'auteur est piloté par l'éditeur (formes et items
  s'ajoutent comme nœuds dans la scène). Le test runtime hors éditeur n'a produit
  aucune instance sans configuration préalable en éditeur. Non adopté : le
  manifeste déterministe est reproductible, versionnable, et suffit pour 380
  placements. Bénéfice attendu de ProtonScatter : vitesse d'auteur et
  modification non destructive ; coût : dépendance, état non versionné.
- **Abattage V0.2.1, audit du clic** : les traces historiques ci-dessus
  appelaient directement `strike()` et ne vérifiaient pas le routage du clic.
  L’inventaire consommait le clic de la hache avant la scène. L’inventaire
  délègue maintenant cette attaque au World Lab, qui résout le contact au signal
  d’impact. Le HUD et l’impact utilisent la même portée de 2,5 m, le même rayon
  et la même validation du tronc. Un rayon sans contact ne blesse aucun arbre.
- **Diagnostic d’entrée** : lancer `tools/world_lab_v02/diagnose_wood.gd` avec
  `--script` et ajouter `-- --diagnose-wood` pour la trace détaillée. Le script
  injecte la touche rapide et le clic dans Godot, en première et troisième
  personne. Pour la recette visuelle, lancer directement
  `res://labs/world_lab_v02/world_lab_v02.tscn` et équiper la hache (9 par défaut).
  Le lancement standard du projet ouvre le menu principal.
- **Terrain3D** exige une caméra et une cible de collision : sans joueur, le
  terrain est visible mais sans collision. Câblé dans `world_lab_v02.gd`.
- Les MultiMesh de végétation sont construits au **runtime** : leurs buffers ne
  survivent pas à la sauvegarde de scène. Le manifeste reste la source.
- Les feuilles Sapling sont des cartes simples, sans texture : les couronnes sont
  plus plates que le pin d'origine.
- Rochers et troncs s'enfoncent volontairement dans la pente amont (jusqu'à
  1,35 m) : c'est ce qui évite le flottement.
- Pas de streaming, pas de LOD de végétation, pas de persistance.
- `addons/terrain_3d` (45 Mo) et `addons/proton_scatter` sont présents dans le
  worktree mais non commités.

## Versions

- Godot 4.7.2 stable (D3D12, Forward+)
- Terrain3D 1.1.0 (MIT)
- ProtonScatter 4.2.0 (MIT)
- Blender 5.3, Sapling (GPL-2.0-or-later)
- AmbientCG Ground023/Ground037/Rock063 (CC0)
