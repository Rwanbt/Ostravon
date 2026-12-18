# Rigging et architecture des personnages — fiche connaissance

## Connaissances essentielles

- **Ce que les REA documentent réellement.** Le seul dossier qui inventorie un
  squelette et des contrôles IK de manière structurée est **Mirror's Edge** :
  rig UE3 humanoïde + os helpers DICE (`*Roll` de distribution de torsion,
  `Left/RightHand_GameIK`, genoux helpers, `CameraJoint`/`EyeJoint`,
  `Left/RightWeapon`, `SpineX*`, `HipsControl`/`RootControl`). Les 37 maillages
  de `CookedPC/Characters` font **79 à 108 os** (20 hiérarchies reconstruites :
  les rigs « cop » 88 os, personnages nommés 102–108, « heavies » 79–80) ; les
  clips n'animent qu'un sous-ensemble (70 pistes dans le set joueur). Les
  contrôles déclarent `LeftFootPlacementControl`/`RightFootPlacementControl`
  (offset, orientation au sol, bornes), `Left/RightHandWorldIKController`
  (cible monde + joint target) et `LeftHandLocalIKController` (cible locale
  pour arme/échelle). `REA-CONFIRMED` (noms, hiérarchie partielle) ;
  `REA-INFERRED` (rôle comportemental des contrôles).
- **Corps 1P = système séparé, pas simple astuce caméra.** Mirror's Edge livre
  un paquet de maillage `_1P` par personnage, des arbres anim `AT_C1P`/`AT_C3P`
  distincts, un FOV modèle 1P (100) séparé, `SyncLegMovement` /
  `UpdateLegToWorldMatrix`, et un offset caméra « swan-neck ». Le maillage 1P et
  le 3P sont distincts dans les preuves ; leur éventuel partage de squelette
  n'est pas établi. `REA-CONFIRMED` / `REA-UNKNOWN`.
- **Delta Force (UE5) expose une façade d'animation technique** : 722 classes
  liées à l'animation, PoseSearch motion matching + BlendSpace, poses
  snapshot (`ECharacterSnatshotBasePose` 28 + 4 sous-poses), foot IK,
  turn-in-place, upper body en couches, **IK main gauche séparée 1P/3P**
  (`FPPCheckAndFixLeftIK`, `TPPCheckAndFixLeftIK`), gestion LOD/URO. Ce sont
  des **noms de classes et enums** : aucune hiérarchie d'os, aucun poids, aucune
  valeur. `REA-DECLARED`.
- **Apex Legends** expose des requêtes d'os/attachments au script
  (`LookupBone`, `GetBoneOrigin`, `GetBoneAngles`, `GetAttachment*`,
  `Get/SetPoseParameter`, bodygroups) et 1 030 activités anim ; **pas de
  squelette ni de retarget** documenté. `REA-DECLARED`.
- **Rogue Company** : sélection de montage par direction
  (`BPI_GetAlternateDodgeRoll -> MontageToPlay, MontagePlayRate`), overrides
  par skin (`GetSkinnedAnimMontage_bHasOverride`), notifies ; clips et valeurs
  bloqués dans le pak. **Bodycam** : ALS 66 blueprints, ragdoll partiel,
  `RagdollFeetPlacement`, ABP par arme ; pas de structure de rig.
  `REA-DECLARED` / `REA-UNKNOWN`.
- **Road to Vostok** : inventaire historique de personnages riggés en GLB
  (`Bandit` 17 050 triangles / 33 os, `Guard` 14 080, `Military` 16 160) et bras
  FPS + arme (49 001 triangles avec arme, 15 078 pour les bras seuls), sans
  analyse de hiérarchie ni de retarget. `REA-VERIFIED_LOCAL` (inventaire passé).
- **Limite forte** : aucun dossier REA ne documente le squelette, le
  retargeting, le root motion, l'IK des mains/pieds ou le ragdoll d'un jeu en
  détail comportemental. Les éléments utilisables sont des **principes
  d'architecture** (séparation 1P/3P, sockets d'os, IK cible monde + joint
  target, helpers de torsion) — pas des squelettes à copier.

## Sources exactes

- `REA-Game:games/mirrors-edge/analysis/13-character-rig-and-animation-inventory.md`
  (os, clips par famille, contrôles IK, notifies) ;
  `16-hierarchy-and-notify-timing.md` (format de record 52 octets, 79–108 os,
  hiérarchie, notifies) ; `05-animation-and-first-person-body.md` (swan-neck,
  FOV 1P, API 1P, springs) ; `14-animation-package-data.md` (3 469 séquences,
  123 paquets) ; `15-animation-clip-data.md` ; `12-integration-readiness.md`.
- `REA-Game:games/delta-force/analysis/20-animation-system.md` ;
  `REA-Game:games/apex-legends/analysis/09-animation-and-predicted-events.md` ;
  `REA-Game:games/rogue-company/analysis/06-animation-pipeline.md` ;
  `REA-Game:games/bodycam/analysis/04-realism-and-immersion.md` (ragdoll partiel) ;
  `REA-Game:games/road-to-vostok/analysis/03-assets-terrain-rendering.md`
  (inventaire personnages/bras).
- Références distantes : `REA-Game:research/reference-games/ozz-animation/`
  (échantillonnage/squelette), `gltf-transform/` (dépendances d'animation),
  `o3de/` (priorités de transitions), `godot-engine/` (docs natives).

## Limites

- Aucune observation runtime, aucune mesure de déformation, aucun ragdoll
  validé dans REA.
- Mirror's Edge : poids des contrôles IK, topologie complète du graphe anim,
  skinning réellement utilisé et partage éventuel 1P/3P non prouvés.
- Pas de données de squelette pour Apex, Delta Force, Rogue Company, Bodycam,
  SOTF, Valheim, Subnautica 2, The Finals, etc. **Ne jamais inventer un
  squelette de jeu** à partir de son genre ou de vidéos.
- Les tests et mesures OC (Human Rig Factory, prise à deux mains) sont des
  expérimentations **locales Ostravon**, pas des faits REA ; plusieurs sont non
  suivis/non fusionnés et attendent une recette humaine.
- Licences à qualifier avant diffusion : sorties GEM-X/SOMA-X, poids GEM-X
  (NVIDIA Open Model License), détecteur HumanArt YOLOX (termes fournisseur à
  clarifier), Blender/FFmpeg GPL en processus séparé. Le mannequin Quaternius
  et `human_foundation.glb` sont documentés CC0 ; ne pas embarquer MPFB.

## Implications pour Ostravon

État actuel (`dev` `a8121a8`, `OST-CODE`/`OST-DOC`) :
`mannequin-preview.glb` (Quaternius, 65 os : 52 animés + `root` + 12 feuilles,
30 clips à 30 i/s), `human_foundation.glb` (MPFB/MakeHuman 53 os, A-pose,
294 morphs/155 paramètres anatomiques, CC0), `human_adaptive_rig.gd`,
`human_retarget.gd` (transfert déjà testé des 30 clips vers 53 os selon la doc),
`human_limb_ik.gd`, `human_equipment_sockets.gd`,
`human_equipment_calibration.gd`, `human_fpv_visibility.gd`,
`human_visibility_bounds.gd`. Les sockets `HumanEquipmentSockets` publient 12
ancres (`hand_l/r`, `head`, `pelvis`, `spine*`, `neck`, `shoulder_l/r`, `back`)
avec **offsets identité par défaut** : pas de grips d'arme authorés ni de
solveur IK dans les sockets ; FPV complet/gear/qualité visuelle restent ouverts
(`CHARACTER_ANATOMY_SOCKETS_FPV.md`, `CHARACTER_PROFILE_P0.md`).

Travaux locaux `exp/human-rig-factory-v02` (`a8121a8`, docs et labs **non
suivis**) et `feat/animation-mining-v01` (`d41c2e8`, assets/scripts non suivis) :

- L'import Godot est fidèle (réduction de clés 404–410/414 ; écart max
  0,65° / 9,5 mm) : la perte de naturel ne vient pas d'abord du format ou de
  l'import. `OST-DOC`.
- Le premier retargeteur P0.2 appliquait les rotations monde comme locales :
  51/52 os > 1°, jusqu'à 180°, déplacements jusqu'à 1,05 m. Le retarget
  bind-space corrigé ramène l'erreur sous 0,01° sur les os mappés (Quaternius
  et Human Foundation). `OST-DOC`.
- Les corrections procédurales P0.3.1 réécrivaient les mains/doigts/outil :
  écart main droite moyen 93,6° (max 129,3°), doigts 47,2°, poignet gauche
  déplacé 215,8 mm en moyenne (max 622,6 mm) par rapport à la capture.
  `OST-DOC`.
- RGB MoCap 1.0.1 accepte Mixamo FBX/VRM/PMX uniquement (GLB Ostravon rejeté),
  pas de mapping d'os personnalisé, pas de glTF natif ; export BVH Native77
  (77 joints, 4 phalanges + bout/doigt) / FBX / blend. SOMA Native77 est un
  squelette de reconstruction, pas un rig de déformation de jeu.
- Recommandation documentée (proposée, non adoptée) : garder Quaternius à court
  terme, corriger la chaîne (bind-space, pas de réécriture des mains, IK
  pondérée seulement), puis faire de `human_foundation.glb` (53 os) le
  **Ostravon Humanoid v0.1** sous validation humaine. Les estimations de coût
  (jours) sont indicatives, non mesurées.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | Deux squelettes disponibles (Quaternius 65 os, Human Foundation 53 os) ; rig adaptatif, retarget, IK analytique, 12 sockets d'équipement, preview personnage, bridge de pose live. `OST-CODE`/`OST-DOC`. |
| Partiellement implémenté | Retarget bind-space validé numériquement mais non intégré en production ; sockets sans offsets de prise autorés ; FPV inférieur existant expérimental, sans qualité acceptée ; masque haut du corps démontré en lab. |
| Amélioration directement applicable | Supprimer/réduire les surcharges procédurales de mains en production ; ajouter des offsets de prise (Marker/Transform3D) sur sockets plutôt que réécrire la capture ; définir un `BoneMap` JSON versionné + test d'erreur angulaire par clip. `BRIDGE-PROPOSAL` |
| Expérimentation nécessaire | Prise à deux mains : mesurer distance paumes/contacts sur tout le clip et en locomotion ; comparer Quaternius vs HF pour tenue d'outil FPS/TPV ; valider la migration HF sur les 30 clips + équipement + réseau ; ragdoll/proxy collisions. |
| Incompatible avec l'architecture actuelle | Adopter SOMA Native77 comme squelette de jeu ; réécrire les rotations de mains capturées en production ; supposer que les jeux étudiés fournissent un rig réutilisable. |
| Intéressant à long terme | Contrat de rig unique joueurs/PNJ/bots (53 os), morphologies/vêtements, French IK procédural, ragdoll complet. |
| Insuffisamment documenté | Hiérarchies/skinning des jeux; IK deux mains outil dans REA ; root motion/retarget dans les jeux ; validation visuelle humaine de tous les essais Ostravon ; licences commerciales des sorties MoCap. |

## Systèmes concernés

- `prototypes/fps-sandbox/systems/character/animation/human_adaptive_rig.gd`,
  `human_retarget.gd`, `human_limb_ik.gd`, `human_equipment_sockets.gd`,
  `human_equipment_calibration.gd`, `human_pose_socket.gd`,
  `human_pose_blend.gd`, `human_live_pose_bridge.gd`,
  `human_fpv_visibility.gd`, `human_visibility_bounds.gd`,
  `human_walk_vertical_ik.gd`.
- `prototypes/fps-sandbox/systems/character/human_dna.gd`,
  `human_character_profile.gd`, `human_preview_avatar.gd`,
  `assets/characters/human/human_foundation.glb`,
  `assets/characters/quaternius/mannequin-preview.glb`.
- `prototypes/fps-sandbox/systems/gunplay/primary_hand_pose.gd`,
  `support_hand_pose.gd`, `upper_body_pose.gd`, `weapon_visual.gd`,
  `weapon_look_pose.gd`.
- Travaux locaux non suivis (worktree `exp/human-rig-factory-v02`) :
  `docs/human-rig-factory-v01/*`, `prototypes/fps-sandbox/labs/human_rig_lab/*`,
  `prototypes/fps-sandbox/labs/playable_human_rig_lab/*` ;
  worktree `feat/animation-mining-v01` :
  `prototypes/fps-sandbox/assets/characters/quaternius/retarget_rgbmocap.py`.
- Docs : `prototypes/fps-sandbox/docs/CHARACTER_PROFILE_P0.md`,
  `CHARACTER_ANATOMY_SOCKETS_FPV.md`, `CHARACTER_EQUIPMENT_FPV_QUALIFICATION.md`,
  `CHARACTER_ASSETS.md`.

## À consulter avant intervention

1. `docs/knowledge/workflows/character-development.md`
2. `docs/knowledge/domains/animation.md` et `APPLICATION_MAP.md` (§ Personnages)
3. Docs `CHARACTER_*` ci-dessus + ADR-0009 (frontières du module humain)
4. `docs/human-rig-factory-v01/README.md`, `02_squelettes.md`,
   `04_experiences.md`, `05_architecture_et_contrat.md`, `06_procedure_mocap.md`,
   `07_validation_et_recette.md` dans le worktree local s'il est présent
5. REA : `games/mirrors-edge/analysis/13`, `16`, `05` ;
   `games/delta-force/analysis/20` ; `games/apex-legends/analysis/09`.

## Expérimentations recommandées (non obligatoires)

- **EXP-RIG-01** — Mesurer, pour chaque clip retargeté, l'erreur angulaire par
  os et l'écart de position main/pied vs source ; critère ≤ 0,01° orientation
  sur os mappés, tableau reproductible versionné.
- **EXP-RIG-02** — Ajouter sur banc de test deux offsets de prise (main
  directrice + main de soutien) sur l'outil et mesurer sur 414 images la
  distance des paumes et des contacts doigt/manche, en corps entier puis en
  masque haut du corps ; ne pas réécrire la rotation capturée.
- **EXP-RIG-03** — Comparer Quaternius 65 os et Human Foundation 53 os sur un
  même panel de 10–30 clips (erreur angulaire, écart extrémités, lisibilité
  1P/3P, coût CPU) avant toute décision de migration.
- **EXP-RIG-04** — Recette humaine de la grille `07_validation_et_recette.md`
  (visuel et ressenti non validés).
