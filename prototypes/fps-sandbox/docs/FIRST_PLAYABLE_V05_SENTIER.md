# First Playable V0.5 — Le Sentier du Relais

Intégration de la proposition `Ostravon-V05-Sentier.zip` dans le véritable First
Playable V0.4.1 local, sans nouveau laboratoire, sans changement réseau et sans
commit. Les corrections V0.4.1 (ramassage TPS, coups à mains nues, 20 kg,
construction, établi) sont conservées.

## Ce qui change par défaut (V0.5)

- Le profil solo `first_playable` omet le bloc PvP temporaire complet, y compris
  `SpawnScreen` et les structures de combat, pour ouvrir le sentier et le
  refuge. Le sandbox et la carte réseau le conservent.
- `first_playable_region.gd` place les 29 ressources du plan (4 branches,
  6 plantes à fibres, 14 pierres, 5 buissons) via `opening_points` du profil
  primitif, sans modifier les quantités, le sac de 20 kg ni les recettes.
- Le relais `RidgeRelay` est monté sur le toit du refuge : pieds posés à
  `y = 2,96` (dessus du toit), silhouette renforcée et balise ambrée plus
  contrastée pour se détacher à l'horizon sans marqueur HUD. Aucun collisionneur
  n'est ajouté au mât décoratif.
- Une seule bande `TrailVerge` en `MultiMesh` (851 touffes, 30 sommets et
  10 triangles par touffe, sans collision ni ombre portée) habille les abords du
  sentier. Les couleurs ont été ajustées sur la palette observée des textures
  Terrain3D (olive/sec mat, sans blanc surexposé).
- Les textes permanents monde et HUD sont retirés en V0.5 (y compris le label du
  marchand et les étiquettes de ressources). Les prompts sous le réticule, les
  retours de transaction, le sac et les raccourcis restent actifs.
- La première indication `Tab/K` apparaît une seule fois pendant quatre secondes
  après le premier gain et suit les touches remappées via `InputBindings`.
- `-- --legacy-opening` après les options Godot restaure la présentation V0.4.1
  par le même menu : bloc PvP, wall de spawn, cercles historiques, textes et HUD
  d'origine, sans relais ni herbes de sentier.

## Vérifications

- Godot 4.7.2, préférences isolées, import sans erreur.
- `first_playable_region_test.gd` : valide sans puis avec `-- --legacy-opening`.
- `first_playable_region_scene_test.gd` : scène réelle (PvP selon mode, positions,
  hauteurs, collisions, lisibilité des deux premiers objets, textes retirés,
  indice remappé 4 s, parité FPS/TPS, PvP sandbox et réseau), 35/35 ; en mode
  legacy 15/15.
- `first_playable_v05_traversal_test.gd` : traversée continue depuis le menu sans
  téléportation ni injection (branche, fibres, buisson, pierres, cordes, hache,
  premier pin, dix arbres, établi, marteau, fondation), 56/56.
- 30 suites pertinentes : 1 568 vérifications, 0 échec, dont les 27 suites
  V0.4.1 (`first_playable_rectte_test`, `first_playable_construction_tps_test`,
  `first_playable_full_session_test` incluses).
- Captures fenêtrées D3D12 Forward+ appariées dans
  `docs/first-playable-v05-captures/` : `v041-*` (legacy) et `v05-*` (V0.5) pour
  `depart`, `10m`, `25m`, `refuge`, `refuge-courtyard`, en FPS et TPS, même
  caméra et même résolution 1280×720.
