# Workflow — développement personnage et rigging

Pour toute mission squelette, rig, retarget, IK, sockets, tenue d'outil,
équipement FPS/TPV, morphologie ou migration de personnage.

## 1. Cadrer

- Lire `domains/character-rigging.md`, `domains/animation.md` et
  `APPLICATION_MAP.md` § Personnages.
- Vérifier l'état du dépôt (`dev` `a8121a8`) et des travaux locaux (worktree
  `exp/human-rig-factory-v02` : docs/labs non suivis ; worktree
  `feat/animation-mining-v01` : assets/scripts non suivis ; projet local P03
  hors dépôt). Ne pas modifier ces travaux sans mandat ; créer un
  worktree/branche isolés pour toute intervention.
- Lire les décisions/contrats humains disponibles dans le Vault (lecture seule,
  pas de recopie) et l'ADR-0009 (frontières du module humain).

## 2. Vérifier les sources

- `REA-Game:games/mirrors-edge/analysis/13-character-rig-and-animation-inventory.md`,
  `16-hierarchy-and-notify-timing.md`, `05-animation-and-first-person-body.md` :
  seuls éléments structurés (os helpers, IK pied/main, miroir 1P/3P, FOV 1P).
- `REA-Game:games/delta-force/analysis/20-animation-system.md` (facade UE5,
  IK main gauche 1P/3P, PoseSearch), `games/apex-legends/analysis/09-animation-and-predicted-events.md`
  (requêtes d'os/attachments), `games/rogue-company/analysis/06-animation-pipeline.md`
  (montage/override peau), `games/road-to-vostok/analysis/03-assets-terrain-rendering.md`
  (inventaire 33 os/bras FPS).
- Rappel : ces REA ne fournissent **aucun squelette de jeu réutilisable** ni
  mesure de ragdoll/retarget ; ne pas inventer de hiérarchie.

## 3. Examiner l'état actuel

- Squelettes : `assets/characters/quaternius/mannequin-preview.glb` (65 os,
  30 clips) et `assets/characters/human/human_foundation.glb` (53 os, A-pose,
  morphs, CC0).
- Code : `systems/character/animation/human_adaptive_rig.gd`,
  `human_retarget.gd`, `human_limb_ik.gd`, `human_equipment_sockets.gd`,
  `human_equipment_calibration.gd`, `human_pose_socket.gd`, `human_pose_blend.gd`,
  `human_live_pose_bridge.gd`, `human_fpv_visibility.gd`,
  `human_visibility_bounds.gd` ; `systems/character/human_character_profile.gd`,
  `human_preview_avatar.gd`, `human_dna.gd` ;
  `systems/gunplay/{primary_hand_pose,support_hand_pose,upper_body_pose,weapon_visual}.gd`.
- Docs : `docs/CHARACTER_PROFILE_P0.md`, `CHARACTER_ANATOMY_SOCKETS_FPV.md`,
  `CHARACTER_EQUIPMENT_FPV_QUALIFICATION.md`, `CHARACTER_PLAYER_CREATOR.md`,
  `CHARACTER_ASSETS.md` ; `labs/character_lab/*`, `labs/animation_lab/*`.
- Travaux locaux (worktree `exp/human-rig-factory-v02`) :
  `docs/human-rig-factory-v01/*` (notamment `04_experiences.md`,
  `05_architecture_et_contrat.md`, `06_procedure_mocap.md`,
  `07_validation_et_recette.md`) et `prototypes/fps-sandbox/labs/human_rig_lab/*`
  (sous `prototypes/fps-sandbox/`) ; worktree `feat/animation-mining-v01` :
  `prototypes/fps-sandbox/assets/characters/quaternius/retarget_rgbmocap.py`
  (ancienne version à ne pas réutiliser telle quelle).

## 4. Concevoir sans casser le personnage actif

- **Règle court terme** : garder le mannequin Quaternius actif ; ne pas migrer
  vers `human_foundation` sans validation humaine et comparaison chiffrée.
- **Retarget** : espace de bind corrigé (pas rotations monde→locales), gestion
  des poses de repos T→A (alignement arc-court), échelle bassin, contact
  semelle ; mapping versionné (`BoneMap` JSON) et test d'erreur angulaire par os.
- **Prise d'outil / deux mains** : privilégier des repères (`Marker3D` ou
  offsets de socket) dans le repère du modèle + IK deux os existante
  (`TwoBoneIK3D`/`GunplaySupportHandPose`) pour la main de soutien ; conserver
  la rotation capturée de la main directrice (ne plus réécrire paumes/doigts
  par script) ; limiter l'IK à une correction de contact pondérée ; mesurer
  distances paume/manche, contacts doigts, intersections et stabilité en
  mouvement.
- **Mesh/1P** : ne pas produire un corps 1P ou des changements de maillage dans
  une mission de rig ; réutiliser `HumanFpvVisibility` et ses gardes ; ne pas
  toucher `player/` ou les collisions de gameplay sans mandat.
- **Nouvel asset** : vérifier licence/provenance (`assets/**/CREDITS.md`,
  licence du modèle/outil) avant ajout ; pas d'asset propriétaire de jeu ;
  respecter la limite 4 influences, poids normalisés, orientation +Y, unités m.
- Éviter : remplacer le squelette par SOMA Native77, embarquer MPFB, éditer en
  place un GLB existant, modifier les 30 clips de production, ou ajouter une
  seconde copie d'un script de retarget sans source unique.

## 5. Tester et mesurer

- Tests headless : suites fondation humaine, rig adaptatif, animation
  personnage, transitions, équipement, sockets, FPV, playable lab (voir
  `07_validation_et_recette.md` et `tests/`).
- Mesures obligatoires pour un retarget : erreur d'orientation par os mappé
  (objectif ≤ 0,01° sur les os mappés, ou seuil convenu), écart d'import Godot
  (< 0,65° / 10 mm constaté sur les essais), position des mains/pieds vs source,
  contact semelle. Pour une prise : distance paumes/outil sur tout le clip,
  en corps entier et avec locomotion masquée.
- Captures/vidéos dans un dossier de vérification du lab ; grille de recette
  humaine remplie (OK/À améliorer/KO/Non testé) — la qualité visuelle et le
  ressenti ne se déduisent pas des tests.

## 6. Documenter et clôturer

- Mettre à jour la fiche `domains/character-rigging.md` si un fait validé
  change ; consigner limites, licences et commandes. Ne pas publier de contenu
  privé. Présenter à Scott avant commit/push/merge définitifs ; ne jamais
  pousser sans autorisation.
