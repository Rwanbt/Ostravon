# Menu radial de construction — V2 visuelle (miniatures réelles + aperçu 3D)

> Statut : expérimental, branche `exp/construction-p016`, base `8adfa29`
> (P0.1.6). Aucun commit, aucun push, aucun merge. Les contrats et fichiers
> P0.1.6.1 d'un autre agent (`construction_catalog.gd`,
> `construction_piece_factory.gd`, `construction_profiles_axis_v3_roof.json`,
> laboratoires P0.1.6.1) n'ont pas été modifiés par cette mission.

## 1. Ce qui change

Le radial existant garde son API et ses raccourcis (7 catégories / 13 pièces
P0.1.5, 8 catégories avec `roofs` / « Toits » et 28 pièces P0.1.6, souris,
molette, clic gauche, clic droit, `Échap`, `B`, `Entrée`, `Espace`,
`snapshot()`, `selected_*`, `open_menu`, `cycle_entry`, `handle_input`,
`select_category`, `select_profile`, `confirm_current`, `cancel_menu`).

Il ajoute :

- une **miniature 3D réelle** par secteur, rendue hors écran depuis
  `ConstructionPieceFactory.build_visual(profile)` (GLB réel si
  `profile.model` existe, sinon kit procédural en bois), mise en cache
  mémoire + disque ;
- un **aperçu central agrandi** de la pièce sélectionnée, en 3D live avec
  rotation lente à **15°/s** (désactivable) ;
- des **sous-catégories** lues depuis les métadonnées de profil
  (`subcategory` optionnel, sinon déduites du `role`) et exposées dans
  `snapshot()[i].subcategories` ;
- des **pastilles de variante** discrètes (toitures : `26°`/`45°`,
  `demi-largeur`, `demi-portée`, `débord`, `faîtière`, `pignon`, `chevron`,
  `poutre faîtière` ; murs : `Variante A/B/C` si `variant` est présent) ;
- un **emplacement de coûts** honnête : « Coûts : à définir » tant qu'aucun
  profil ne déclare `resource_costs` ; si le champ optionnel existe
  (`[{"item_id": "...", "quantity": N}]`), il est affiché tel quel, sans
  recette inventée ;
- des compteurs de cache et de temps de génération exposés
  (`thumbnail_counters()`, `selected_entry_info()`).

## 2. Architecture

| Fichier | Rôle |
| --- | --- |
| `construction_radial.gd` | Hôte du menu : secteurs, navigation, libellés compacts, badges, orchestration du cache et de l'aperçu. |
| `construction_radial_glyph.gd` | Glyphes de secours dessinés en code (extraits de l'hôte pour borner sa taille ; le radial expose toujours `_draw_piece_glyph`). |
| `construction_radial_metadata.gd` | Dérive **toutes** les métadonnées du profil (sous-catégorie, libellé, dimensions courtes `2,00 × 0,30 × 2,00 m`, pente, badge, coûts, clé de miniature). Aucun second catalogue de pièces. |
| `construction_radial_stage.gd` | Scène hors écran partagée : caméra orthographique isométrique (élévation 35,264°, azimut 45°), éclairage neutre (clé + appoint + ambiante), fond transparent, cadrage automatique sur l'AABB du visuel. |
| `construction_radial_thumbnails.gd` | Cache mémoire + disque (`user://construction_radial_thumbnails_v2/`), rendu `SubViewport` 128×128 RGBA, file asynchrone non bloquante, compteurs, fallback. |
| `construction_radial_preview.gd` | `SubViewportContainer` central : visuel réel de la pièce sélectionnée, cadrage sphérique sûr en rotation, rotation Y à 15°/s. |

### Registre unique et sous-catégories

- `ConstructionCatalog.ALL_CATEGORIES` et les profils restent la seule source.
- `subcategory_id(profile)` : `profile.subcategory` s'il est non vide, sinon
  `profile.role`, sinon la catégorie.
- `subcategory_label(profile)` : `subcategory_label` explicite, sinon table de
  traduction des rôles connus (`roof_slope` → `Pentes`, `roof_gable` →
  `Pignons`, `wall` → `Murs`, …), sinon slug humanisé. Cette table ne liste
  aucune pièce : elle ne fait que traduire des rôles déjà validés par le
  contrat.
- `snapshot()` conserve `id`, `label`, `entries`, `selected_profile_id` et
  ajoute `subcategories: [{id, label, entries}]`. L'ordre des `entries` d'une
  catégorie est inchangé (compatibilité P0.1.5/P0.1.6) ; les sous-catégories
  regroupent les mêmes identifiants sans perte ni doublon.
- `subcategories_for_category(category_id)` expose le groupe courant.

### Cache et vignettes automatiques

- Clé stable : SHA-256 tronqué (16 caractères) de la version de clé
  (`radial-v2.1`) + `id`, `model`, `role`, `category`, `base_size`, `color`,
  `variant` et métadonnées `roof` utiles. Fichier :
  `user://construction_radial_thumbnails_v2/<id>_<hash>.png`.
- Un changement de modèle, de taille ou de toiture change la clé et invalide
  uniquement la miniature concernée.
- `request()` : hit mémoire → hit disque (PNG 128×128 RGBA valide, signature
  PNG vérifiée) → miss mis en file. Un fichier corrompu est traité comme un
  miss, sans spam d'erreurs du décodeur.
- `pump(host)` est appelé une fois par image par le radial tant que le menu
  est ouvert : une génération hors écran à la fois (coroutine après
  `RenderingServer.frame_post_draw`), préchauffage paresseux du reste du
  catalogue à 2 profils par image. L'ouverture n'attend jamais le rendu.
- Compteurs : `memory_hits`, `disk_hits`, `cache_misses`, `rendered`,
  `render_failures`, `render_unavailable`, `save_failures`,
  `total_generation_ms`, `average_generation_ms`, `last_generation_ms`,
  `cached_memory`, `pending`.
- Rendu indisponible (`--headless`, option `render_enabled=false`) ou échec :
  état `failed`, fallback glyphe dessiné (les glyphes existants sont
  conservés). Un texte `failed` n'est jamais réessayé en boucle.
- Options de `configure(catalog, options)` :
  `cache_dir`, `thumbnails` (défaut vrai), `preview_3d` (défaut vrai),
  `preview_rotation` (défaut vrai), `render_enabled` (défaut vrai),
  `prewarm` (défaut vrai).

### Aperçu central 3D

- `ConstructionRadialPreview` crée son `SubViewport` seulement quand le rendu
  est disponible (aucun nœud 3D en headless : la rotation reste testable).
- La caméra cadre la sphère englobante du visuel (`rotation_safe`) pour que
  la rotation lente ne coupe jamais la pièce.
- `preview_rotation_degrees()`, `set_preview_rotation_enabled(bool)`,
  `preview_is_rendering()` permettent tests et perf. En headless sans rendu,
  le centre dessine la miniature agrandie ou le glyphe.

### Affichage compact

- Secteur : pastille sombre + miniature 128 px (ou glyphe), anneau accent sur
  le secteur visé, pastille de variante sous la miniature.
- Centre : aperçu 3D agrandi dans le disque central.
- Pied de menu (panneau discret) : `Catégorie · Sous-catégorie · n/N`, nom,
  dimensions courtes + pente si pertinente (`2,00 × 1,11 × 2,00 m · 26°`),
  badge de variante (masqué s'il est vide), `Coûts : à définir`, voisins
  précédent/suivant, rappel des contrôles.
- Libellés de secteur placés à l'extérieur de l'anneau pour ne plus recouvrir
  les miniatures ; disposition recalculée selon la hauteur disponible.

## 3. Mesures

Machine : Windows, Godot 4.7.2, Forward+ D3D12, NVIDIA RTX 5070. Les chiffres
headless sont pris avec `--headless --fixed-fps 60` ; les chiffres réels en
fenêtre 1280×720. Les mesures « avant » utilisent le radial de `8adfa29`
exécuté dans la même passe (les premiers appels incluent l'échauffement du
moteur : les comparer comme ordre de grandeur).

### Headless — V2 (28 pièces)

| Indicateur | Avant (`8adfa29`) | Après V2 |
| --- | ---: | ---: |
| `configure` | 6,62 ms (1er appel) | 1,53 ms |
| `open_menu` | 0,30 ms | 4,68 ms (1er appel, préchauffage lazy mis en file) |
| `snapshot` | 0,007 ms | 0,018 ms |
| 200 cycles molette | 40,78 ms | 16,94 ms |
| Mémoire Δ `configure` | +3,63 Mo (1er appel) | +0,27 Mo |

### Headless — catalogue simulé de 100 pièces

| Indicateur | Avant | Après V2 | Seuil test |
| --- | ---: | ---: | ---: |
| `configure` | 1,79 ms | 1,5–1,9 ms | ≤ 750 ms |
| `open_menu` | 0,26 ms | 0,77–0,82 ms | ≤ 50 ms |
| `snapshot` | 0,007 ms | 0,028–0,032 ms | ≤ 50 ms |
| 200 cycles molette | 37,22 ms | 19,4–22,1 ms | ≤ 500 ms |
| Mémoire Δ | +0,22 Mo | −0,39 Mo (bruit de mesure) | ≤ 32 Mo |

Le catalogue de 100 pièces est un JSON valide généré en mémoire (8 catégories,
sous-catégories explicites ou déduites, variantes, toitures 26°/45°), chargé
par le contrat strict inchangé. Aucune miniature n'est rendue en headless :
le coût d'ouverture reste sub-milliseconde.

### Rendu réel fenêtré (1280×720, D3D12)

| Mesure | Valeur |
| --- | --- |
| V2 28 pièces, génération à froid | `configure` 5,39 ms, `open_menu` 23,0 ms, 28 miniatures en 65 images / 538 ms, cumul rendu 492 ms (moy. 17,6 ms, dernière 52,0 ms), mémoire Δ +8,56 Mo |
| Scène P0.1.6, radial réel | `open_menu` 5,7 ms, 28 miniatures prêtes en 64 images / 431 ms (cumul 353 ms, moy. 12,6 ms), 0 hit disque, 28 miss, `snapshot` 0,049 ms |
| Cache chaud (nouvelle instance) | `open_menu` 27,3 ms (init. du `SubViewport` d'aperçu), 14 hits disque en 3 images, 0 rendu, 0 miss |
| Exemple `roof_slope_2m_26` | PNG 128×128 RGBA, alpha des 4 coins 0,000, 2 432 px opaques (14,8 %), 8 couleurs distinctes |

Le temps d'ouverture inclut la création du `SubViewport` d'aperçu 3D ; la
génération des miniatures se poursuit en arrière-plan (~0,4–0,55 s pour 28
pièces) et les glyphes restent affichés jusque-là (`v2_radial_fallback.png`).

## 4. Captures réelles

Générées par `tests/construction_radial_v2_render_test.gd` dans
`docs/construction-radial-v2-captures/` :

- `v2_radial_overview.png` — radial ouvert sur la scène P0.1.6, miniatures
  réelles chargées, catégorie Toits / Pentes 1/15.
- `v2_radial_roof_subcategory.png` — sous-catégorie toiture « Débords » 4/15
  (`Débord de toit — 26°`, badge `26° · débord`).
- `v2_radial_roof_variant.png` — variante `Demi-toit largeur — 26°`
  (badge `26° · demi-largeur`, dimensions `1,00 × 1,11 × 2,00 m`).
- `v2_radial_glb_workbench.png` — pièce GLB réelle `workbench` : miniature
  issue du GLB, aperçu central 3D agrandi, `Coûts : à définir`.
- `v2_radial_fallback.png` — état de secours immédiatement après ouverture :
  glyphes dessinés dans les secteurs, aperçu central déjà en 3D.

Défauts corrigés après inspection des captures : libellés de secteur qui
chevauchaient les miniatures (déplacés hors anneau, mise en page recalculée
selon la hauteur), panneau de pied trop large et chevauchant le secteur bas
(réduit à 120 px et centré dans l'espace libéré), éclairage des vignettes
trop sombre (clé 1,35 / appoint 0,45 / ambiante 0,72).

## 5. Limites connues

- Les miniatures ne sont générées/réchauffées que radial ouvert ; un premier
  menu ouvert sur un catalogue froid affiche les glyphes ~0,4–0,6 s.
- Le cache disque n'est pas purgé automatiquement : un changement de visuel
  crée une nouvelle clé, les anciens PNG restent dans le dossier `user://`.
- Les pièces très fines (pente, chevron, pignon) occupent peu de pixels dans
  une miniature cadrée sur leur AABB iso ; elles restent lisibles et leur
  badge porte l'information de variante.
- En headless ou avec `render_enabled=false`, aucune image n'est rendue :
  glyphes de secours uniquement (comportement voulu pour les tests).
- Le badge de variante toiture est déduit de `profile.roof` (`kind`,
  `pitch_degrees`, `width_m`, `run_m`) ; un futur `variant` explicite est
  ajouté au badge s'il est fourni.
- `resource_costs` n'existe dans aucun profil actuel : seul le placeholder
  est affiché. Le format attendu est
  `[{"item_id": "...", "quantity": N}]` (alias `id` accepté).
- Les captures P0.1.6 gardent le HUD du laboratoire au-dessus du radial en
  haut à gauche, comme les captures P0.1.6 existantes.

## 6. Compatibilité B.2 / B.3

- **B.2 (GLB existants)** : `workbench` déclare déjà `model` ; sa miniature
  et son aperçu proviennent du GLB réel (`ConstructionPieceFactory.build_visual`).
- **B.3 (futurs profils GLB ou procéduraux)** : tout profil ajouté au registre
  apparaît automatiquement dans sa catégorie, sa sous-catégorie (`subcategory`
  ou rôle), avec sa miniature rendue depuis `model` s'il existe, sinon depuis
  le kit procédural de secours. Le test headless vérifie un profil B.3 simulé
  (`b3_workbench_clad`, GLB, `subcategory`, `variant`, `resource_costs`,
  clé de cache distincte du procédural).
- Aucun champ existant du contrat n'est modifié ; `subcategory`,
  `subcategory_label`, `variant` et `resource_costs` sont optionnels et lus
  sans validation supplémentaire.

## 7. Commandes de test

```powershell
$godot = 'C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$proj  = '<worktree>/prototypes/fps-sandbox'

# Headless V2 (73 vérifications, mesures et seuils affichés)
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_radial_v2_test.gd

# Rendu réel non-headless + captures PNG
& $godot --path $proj --script res://tests/construction_radial_v2_render_test.gd -- --outdir=<dossier absolu>

# Non-régression
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_p012_test.gd
& $godot --headless --fixed-fps 60 --path $proj --script res://tests/construction_p016_test.gd
```

Résultats de référence de cette passe :

- `construction_radial_v2_test.gd` : **73 passed, 0 failed**.
- `construction_radial_v2_render_test.gd` : **26 passed, 0 failed**.
- `construction_p012_test.gd` : **99 passed, 0 failed**.
- `construction_p016_test.gd` : **81 passed, 0 failed**.
