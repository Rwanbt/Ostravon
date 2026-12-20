# Validation du Knowledge Bridge — scénarios simulés

État : 2026-12-18. **Simulation documentaire uniquement** : aucun gameplay,
asset, animation, scène ou branche existante n'a été modifié ; aucun jeu n'a
été lancé ; aucun test Godot n'a été exécuté pour cette validation (Godot
n'était pas dans le `PATH` de la session). Les volumes sont mesurés en octets
sur les fichiers réels (estimation tokens = octets ÷ 4, heuristique) et
comparés au corpus texte/données de REA-Game (~31,87 Mo, ~7,97 M tokens
estimés ; 1 300 fichiers texte/données). La validation opérationnelle finale
des trois missions représentatives (Construction Factory, Animation Factory,
Boucle économique) est dans `OPERATIONAL_VALIDATION_V01.md`.

## Synthèse des volumes chargés

| Scénario | Fiches + workflow (octets / tokens est.) | Sources originales consultées (octets) | Total (octets / tokens est.) | Part du corpus REA | Réduction vs lecture exhaustive REA |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1. Snapping toiture | 3 docs — 26 976 / ~6,7 k | 85 274 (2 REA + 2 fichiers locaux) | 112 250 / ~28,1 k | 0,35 % | ~284× |
| 2. Piochage + locomotion | 5 docs — 51 446 / ~12,9 k | 42 992 (2 REA + 3 docs locales) | 94 438 / ~23,6 k | 0,30 % | ~337× |
| 3. Prise à deux mains | 4 docs — 38 883 / ~9,7 k | 53 373 (2 REA + 3 docs locales) | 92 256 / ~23,1 k | 0,29 % | ~345× |
| 4. Transition sprint-glissade | 6 docs — 62 719 / ~15,7 k | 74 718 (3 REA + 2 fichiers Ostravon) | 137 437 / ~34,4 k | 0,43 % | ~232× |
| 5. Densité forestière | 4 docs — 36 307 / ~9,1 k | 55 100 (3 REA + 2 docs Ostravon) | 91 407 / ~22,9 k | 0,29 % | ~349× |
| 6. Nouvel objet constructible | 5 docs — 43 469 / ~10,9 k | 73 195 (3 REA + 3 fichiers Ostravon) | 116 664 / ~29,2 k | 0,37 % | ~273× |

Note : les « sources originales consultées » comptent le fichier entier, même
si seule une section est lue ; c'est donc une borne haute. Le noyau minimal
réellement chargé pour router la mission est `INDEX.md` + fiche(s) +
workflow (26,9–62,7 ko, soit ~6,7–15,7 k tokens). Aucun scénario ne charge
`INVENTORY.md`, `CAPABILITY_MATRIX.md`, `APPLICATION_MAP.md` ou `BACKLOG.md`
sauf besoin explicite.

---

## Scénario 1 — Corriger un problème de snapping de toiture

**Routage.** `domains/construction.md` + `workflows/construction-development.md`
(+ `INDEX.md`). Chargement ciblé de `REA-Game:games/valheim/analysis/08-construction-placement.md`
et `REA-Game:games/sons-of-the-forest/analysis/19-placement-and-snapping.md`,
puis du contrat/lab courant dans le worktree `exp/construction-p016` local
(`README_P0161.md`, `construction_placement.gd`).

**Traçabilité.** Valheim : `snappoint` enfants, appariement < 0,5 m, yaw
22,5°, pipeline de statuts, `m_noClipping` opt-in (`REA-CONFIRMED`, code
statique) ; SOTF : `TargetInfo`, extrêmes/45°/quarts, modules par objet tenu
(`REA-DECLARED`/`REA-INFERRED`) ; Ostravon : P0.1.6.1, contrat V3 48 profils,
sockets pitch/portée, codes `NO_COMPATIBLE_ANCHOR`/`COLLISION`, tests
`construction_p0161_test.gd` (`OST-DOC`/`OST-CODE`). **Aucune connaissance
inventée** : la fiche indique explicitement qu'aucune REA ne traite la toiture
modulaire ni les tolérances de joint ; les valeurs P0.1.6.1 sont des
propositions locales non adoptées, pas des faits de jeu.

**Systèmes existants identifiés.** `ConstructionPlacement` (solveur pur,
modes SMART/GRID/FREE, refus structurés), `ConstructionCatalog`/profils JSON,
`ConstructionPieceFactory` (visuel + `convex_colliders`),
`ConstructionState` en mémoire, lab/scène de revue, radial V2 ; calques
`ConstructionLayers` 1/2/4/8/16/32/64.

**Intervention cohérente proposée.** D'abord un diagnostic reproductible
(EXP-CON-01) : mesurer les écarts visuels/collision aux joints 26°/45° sur
appui mur/poteau/poutre et produire la matrice de refus (test headless,
aucune modification de gameplay). Ensuite seulement, corriger la cause dans la
donnée de profil ou le solveur pur (ancre/socket/tolérance bornée) en
préservant les contrats v1/v2 et les codes de refus ; régressions
P0.1.1→P0.1.6.1 + radial + rendu si visuel, recette humaine. **Non fait ici** :
aucun code de construction modifié.

**Quantité de contexte.** 112 250 octets (~28,1 k tokens), **0,35 %** du corpus
REA complet — largement sous une lecture exhaustive (~7,97 M tokens). Les
sources REA ouvertes sont deux rapports ciblés, pas 22 dossiers.

---

## Scénario 2 — Ajouter une animation de piochage pendant la locomotion

**Routage.** `domains/animation.md` + `domains/character-rigging.md` +
`domains/locomotion.md` + `workflows/animation-development.md` (+ `INDEX.md`).
Sources : `REA-Game:games/mirrors-edge/analysis/05-animation-and-first-person-body.md`,
`REA-Game:games/apex-legends/analysis/09-animation-and-predicted-events.md` ;
docs locales Human Rig Factory (`README.md`, `04_experiences.md`) et
`prototypes/fps-sandbox/labs/mining_motion_lab/README.md` (worktree local
`feat/animation-mining-v01`).

**Traçabilité.** Mirror's Edge : état anim dérivé du move, contrôles
procéduraux/notifies (`REA-CONFIRMED` noms/params, comportement partiel) ;
Apex : activités/couches/événements prédits (`REA-DECLARED`) ; Ostravon :
capture 414 images/30 i/s/13,77 s non bouclée, retarget bind-space
(`OST-DOC`), lab Human Rig acteur E avec `AnimationTree` +
`AnimationNodeBlendSpace1D` + `AnimationNodeBlend2` filtré par os : main à
0,04° de la capture pendant que la cuisse suit la marche, jambes figées sans
masque (`OST-DOC`, recette visuelle non faite). **Aucune invention** : la fiche
dit qu'aucune REA ne fournit de recette outil+locomotion/masque chiffrée et
que les mesures locales ne sont pas des faits REA ; le clip non bouclé est
signalé comme limite.

**Systèmes existants identifiés.** `player/character_visual.gd` (AnimationTree,
transition/time scale/seek), `systems/gunplay/upper_body_pose.gd`
(AnimationNodeBlend2 + transition), `labs/animation_lab/*` (grille/contacts non
probants), assets/labs non suivis dans le worktree local
`feat/animation-mining-v01`, lab `human_rig_lab` local.

**Intervention cohérente proposée.** Banc isolé (EXP-ANIM-01/02/03) :
`AnimationTree` avec blendspace locomotion bas du corps + clip
`mining_pickaxe_v01` bouclé en couche d'action masquée par os (filtre par
chemin de squelette), sans réécrire les mains ; mesurer main vs capture,
continuité première/dernière image, suivi des jambes, un impact par cycle,
foot sliding avec grille ; recette humaine (OK/AM/KO/NT) avant toute
intégration. **Non fait ici** : aucune animation/asset modifié.

**Quantité de contexte.** 94 438 octets (~23,6 k tokens), **0,30 %** du corpus
REA (~337× moins qu'une lecture exhaustive).

---

## Scénario 3 — Améliorer la prise d'un outil à deux mains

**Routage.** `domains/character-rigging.md` + `domains/animation.md` +
`workflows/character-development.md` (+ `INDEX.md`). Sources :
`REA-Game:games/mirrors-edge/analysis/13-character-rig-and-animation-inventory.md`,
`REA-Game:games/delta-force/analysis/20-animation-system.md` ; docs locales
`docs/human-rig-factory-v01/{README,04_experiences,05_architecture_et_contrat}.md`.

**Traçabilité.** Mirror's Edge : os helpers (`LeftHand_GameIK`,
`Left/RightWeapon`, roll bones), `LeftHandLocalIKController`/WorldIK avec
joint target, notifies de contact (`REA-CONFIRMED` noms/params, hiérarchie
partielle) ; Delta Force : IK main gauche séparée 1P/3P, PoseSearch (noms,
`REA-DECLARED`) ; Ostravon : 12 sockets à offset identité, essai P03
(Marker3D + `TwoBoneIK3D` via `GunplaySupportHandPose`, écart paumes
théorique < 1 mm, contacts doigts/intersections non garantis, pas de
locomotion), corrections P0.3.1 écrasant la capture (main droite 93,6° moyen,
doigts 47,2°, poignet gauche déplacé 215,8 mm moyen), import Godot fidèle
(0,65°/9,5 mm) (`OST-DOC`/`OST-CODE`). **Aucune invention** : aucun squelette
de jeu n'est supposé ; les limites des mesures locales sont reprises.

**Systèmes existants identifiés.** `human_equipment_sockets.gd`,
`human_limb_ik.gd`, `support_hand_pose.gd`, `primary_hand_pose.gd`,
`weapon_visual.gd`, `character_visual.gd`, via `GunplaySupportHandPose`/
`TwoBoneIK3D`, lab Human Rig (`lab_actor.gd`), projet local P03
(`labs/mining_grip_lab` non modifié).

**Intervention cohérente proposée.** Définir deux offsets de prise (main
directrice + main de soutien) sur sockets/markers dans le repère du modèle,
conserver la rotation capturée de la main directrice, utiliser l'IK deux os
comme correction de contact pondérée ; mesurer sur les 414 images en corps
entier et avec locomotion masquée (distance paumes/manche, contacts doigts,
intersections, extrêmes), ajouter un test de non-régression, puis recette
humaine. **Non fait ici** : aucun rig/socket/asset modifié.

**Quantité de contexte.** 92 256 octets (~23,1 k tokens), **0,29 %** du corpus
REA (~345× moins qu'une lecture exhaustive).

---

## Scénario 4 — Corriger une transition sprint-glissade

**Routage.** `domains/locomotion.md` + `domains/animation.md` +
`domains/camera.md` + `domains/networking.md` +
`workflows/movement-development.md` (+ `INDEX.md`). Sources :
`REA-Game:games/titanfall-2/analysis/16-movement-algebra.md`,
`games/rogue-company/analysis/07-roll-movement-mode.md`,
`games/the-finals/analysis/13-feel-model.md` ; Ostravon
`docs/MOBILITY_REFINEMENT.md`, `player/fps_controller.gd`.

**Traçabilité.** Titanfall 2 : algèbre observée, clamp qui préserve la vitesse
acquise, valeurs ConVar de 2016 (`REA-CONFIRMED`, friction ouverte) ; Rogue
Company : mode custom, courbe, 5 timers, flags de politique, valeurs/clips
bloqués (`REA-DECLARED`/`REA-UNKNOWN`) ; The Finals : modèle de mesure et kit,
aucune constante (`REA-PUBLIC`) ; Ostravon : enum `State`/`Posture`, buffers
`_slide_*`, gravité asymétrique, endurance, `ArenaMovementPrediction`
(historique 128, rejeu 32, tolérances 0,07 m/0,50, comparaison posture/sol/
hauteur/temps glissade/endurance, offset caméra borné 0,23 m) (`OST-CODE`/
`OST-DOC`). **Aucune invention** : la fiche ne prétend pas connaître la cause
du défaut ; elle impose de le reproduire par trace avant correction et indique
qu'aucune constante The Finals n'est disponible.

**Systèmes existants identifiés.** `player/fps_controller.gd`,
`network/arena_movement_prediction.gd`, `player/fps_camera_effects.gd`,
`docs/MOBILITY_REFINEMENT.md`, tests/labs mouvement et réseau.

**Intervention cohérente proposée.** Écrire d'abord une trace reproductible
sprint→glissade→sortie/annulation à `fixed_fps 60` (et 120) avec entrées
horodatées et vitesses par tick (EXP-LOC-01), localiser le tick fautif
(ordre de tick, buffer d'entrée/sortie, `_slide_armed`, condition de posture),
corriger au plus près sans toucher aux constantes hors périmètre, vérifier le
rejeu client/serveur et les tolérances `ArenaMovementPrediction` (EXP-LOC-02),
documenter avant/après, recette humaine du ressenti. Coordination Erwan si un
fichier réseau/caméra est concerné. **Non fait ici** : aucun code de mouvement
modifié.

**Quantité de contexte.** 137 437 octets (~34,4 k tokens), **0,43 %** du corpus
REA (~232× moins qu'une lecture exhaustive) — le scénario le plus large car il
croise locomotion/réseau/caméra.

---

## Scénario 5 — Améliorer la densité forestière

**Routage.** `domains/environment.md` + `domains/performance.md` +
`workflows/asset-development.md` (+ `INDEX.md`). Sources :
`REA-Game:games/road-to-vostok/analysis/03-assets-terrain-rendering.md`,
`05-performance-and-authoring.md`,
`research/reference-games/terrain3d/analysis/01-systems.md` ; Ostravon
`docs/HARVESTABLE_TREES.md`, `labs/world_lab_v02/README.md`.

**Traçabilité.** Road to Vostok : étude historique Godot 4.6.1, 3 cartes
600×600 m sans streaming, herbe 44 tris/5 touffes/fondu 80 m, arbres 412–8 296
tris + billboard 4 tris 70–80 m, ombres/collisions/obstructions fusionnées
8/32/14–16 tris, MultiMesh 600–813 lots / 46 019–60 579 instances / cellules
50 m, 1 110 textures 2,3 Go, pas d'occlusion/streaming, **aucun FPS mesuré**
(`REA-VERIFIED_LOCAL` historique) ; Terrain3D source-first clipmap/LOD/
collisions (`REA-PUBLIC`, pas d'exécution) ; Ostravon : Terrain3D 1.1.0,
heightmap 512×512 à 1 m, 4 régions 256 m, 380 pins MultiMesh 3 variantes,
6 arbres physiques, 40 pierres (36 colliders), 8 souches/12 grumes/12 dépôts,
étude Option A réservoir 12 arbres/30 m non implémentée (`OST-DOC`). **Aucune
invention** : la fiche répète que **aucune mesure FPS/budget** n'existe dans
REA et que les valeurs RTV sont descriptives, non des cibles.

**Systèmes existants identifiés.** `labs/world_lab_v02/world_lab_v02_generator.gd`,
`vegetation_builder.gd`, `terrain3d_builder.gd`, `world_lab_v02.gd`,
`assets/environment/forestry/*`, `docs/HARVESTABLE_TREES.md`,
`systems/harvesting/physical_timber.gd` (coût par arbre actif).

**Intervention cohérente proposée.** Mesurer d'abord (EXP-ENV-01) une
baseline reproductible à 5–6 caméras fixes (FPS P1/P99, CPU/GPU, mémoire,
instances, draw calls), puis balayer uniquement la densité MultiMesh
(×1/×2/×4) à graine/manifeste fixes (EXP-ENV-02) ; comparer le coût d'un pin
MultiMesh vs un `PhysicalTimber` (EXP-ENV-03) et prototyper un imposteur/LOD
isolé (EXP-ENV-04). Ne conclure qu'avec des chiffres et une validation
visuelle humaine ; ne pas toucher aux assets existants ni lancer le réservoir
sans décision. **Non fait ici** : aucune scène/asset modifié, aucun test lancé.

**Quantité de contexte.** 91 407 octets (~22,9 k tokens), **0,29 %** du corpus
REA (~349× moins qu'une lecture exhaustive).

---

## Scénario 6 — Ajouter un nouvel objet constructible

**Routage.** `domains/construction.md` + `domains/inventory.md` +
`workflows/construction-development.md` + `workflows/asset-development.md`
(+ `INDEX.md`). Sources : `REA-Game:games/valheim/analysis/08-construction-placement.md`,
`games/sons-of-the-forest/analysis/11-construction-architecture.md`,
`games/subnautica-2/README.md` ; Ostravon worktree p016
`README_P0161.md`, `construction_catalog.gd` et
`systems/crafting/recipe_catalog.gd`.

**Traçabilité.** Valheim : `Piece.Requirement`, `HaveRequirements`/
`ConsumeResources`, `m_recover`, validation par flags (`REA-CONFIRMED`) ; SOTF :
deux familles construction (libre + plan, drapeau hybride), module registry,
`TargetInfo`, identité perdue à la pose (`REA-DECLARED`/`REA-VERIFIED_LOCAL`) ;
Subnautica 2 : objet = data assets par système, ajouter une ressource = ajouter
des assets (`REA-DECLARED`) ; Ostravon : profils JSON construction, catalogue
de recettes `hands`/`bench`, `CraftTransaction` atomique, `ItemCatalog`/
`InventoryContainer`, marchand JSON (`OST-CODE`/`OST-DOC`). **Aucune invention** :
pas de prix/coût/valeurs repris des jeux ; pas de champ gameplay dans un
manifeste d'asset ; le contrat toiture reste non adopté.

**Systèmes existants identifiés.** `ConstructionCatalog` + profils JSON
(worktree p016 ; profils de base/roof), `ConstructionPlacement`/`State`,
`ConstructionPieceFactory` ; `ItemCatalog`/`lab_items.json`,
`RecipeCatalog`/`recipes_primitive.json`, `CraftTransaction`,
`MerchantCatalog`/`merchant_catalog.json` ; pipeline Asset Factory et
contrats d'assets (`TREE_CONTRACT`, `PRIMITIVE_ASSET_CONTRACTS`,
`docs/CREDITS.md`).

**Intervention cohérente proposée.** Déclarer un profil JSON de construction
nouveau (rôle, catégorie, dimensions, ancres/sockets, collision, rotation)
dans une branche/worktree isolés ; ajouter le visuel/collider via la factory ou
un asset conforme au contrat séparé du gameplay (manifeste sans champ de
gameplay) ; déclarer l'objet et la recette dans les catalogues inventory/craft
existants sans créer de second système ; ajouter le cas à la scène de recette
et aux tests (placement, refus, collision, démontage) ; vérifier la
conservation et, si le lot le demande, le prix dans le catalogue marchand.
**Non fait ici** : aucun profil/asset/catalogue modifié.

**Quantité de contexte.** 116 664 octets (~29,2 k tokens), **0,37 %** du corpus
REA (~273× moins qu'une lecture exhaustive).

---

## Conclusion de validation

- Les six scénarios trouvent leurs fiches et sources en ≤ 2 sauts
  (`INDEX.md` → fiche → source citée), sans charger `REA-Game` en entier.
- Les sources exactes sont nommées, datées par commit/branche et étiquetées
  par niveau de preuve ; les hypothèses et inconnues sont explicites.
- Les systèmes Ostravon existants et les fichiers candidats sont identifiés,
  avec la distinction `dev` vs worktree expérimental local.
- Les interventions proposées restent documentaires ou en banc isolé, sans
  modifier le gameplay ni les travaux d'Erwan.
- La réduction de contexte est d'environ **230× à 350×** par rapport à une
  lecture exhaustive du corpus REA-Game, y compris en comptant les sources
  originales entières.
