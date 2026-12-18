# Caméra — fiche connaissance

## Connaissances essentielles

- **Mirror's Edge : caméra reliée au corps, pas simple pivot.** Le « swan-neck »
  translate le point œil vers l'avant et le bas au-delà de 15° de pitch, selon
  une courbe quadratique (paramètres `StartTranslateAtDegree 15`,
  linéaire 25/25, quadratique 35/30), avec bornes `CameraForwardMax 50` et
  `CameraDownwardMax 40`. Le modèle 1P utilise un FOV séparé (`Model1pFOV 100`)
  et des joints `CameraJoint`/`EyeJoint` dans le squelette. Limites de confort
  explicites pour le wallrun/dodge-jump ; `LookAt` déplace la focale
  post-process et tourne tête ≤ 90° / corps ≤ 10°. `REA-CONFIRMED` (noms,
  valeurs config) ; rôle comportemental `REA-INFERRED`.
- **Bodycam : pile d'immersion en 5 couches indépendantes.** Géométrie
  d'objectif (fish-eye, défocus, aberration), dommages de pellicule, grain
  (par bandes de luminance + jitter au tier qualité max), **mouvement caméra
  comme canal** (shakes dédiés marche, sprint, tir, saut, explosion, dégâts,
  flash, fin de round ; shakes déclenchés par notifies d'animation), audio du
  micro. Chaque couche est réglable ; il existe un override
  post-process par carte (`DA_<Map>_ImperfecterPP`). Les passes sont un graphe
  compute (distorsion → dirt → aberration → halation → grain → film damage →
  entrelacement → artefacts de compression → netteté → overlay). L'optique a
  sa **propre chaîne de rendu** (buffers dédiés, réglages de résolution
  internes). `REA-CONFIRMED` (noms/assets/classes), `REA-UNKNOWN` (valeurs et
  rendu réel).
- **FOV d'arme séparé.** Bodycam : `MPC_FOV`, `MF_Separate_FOV`, chaîne optique
  dédiée. Road to Vostok : viewmodel FOV 50° séparé du monde 70° (étude
  historique). Apex : en visée, champs séparés FOV, FOV viewmodel, fraction de
  lunette, vitesse de déplacement. Ce sont des **principes** ; ne pas copier
  les nombres.
- **The Finals : mesurer avant de régler.** Le dossier 13 sépare quatre
  couches observables : simulation, présentation du corps (caméra + viewmodel +
  état d'animation), feedback (audio/particules/marques/HUD), interface. Il
  fournit un modèle de quantités (dont décalage caméra/capsule, apex caméra vs
  capsule, `t90`, recul, temps d'ADS, latence de feedback) et un kit de mesure.
  Le dossier 15 ne récupère aucune constante du jeu : c'est une prémisse de
  conception (serveur autoritaire, options de présentation séparées du
  gameplay) et une recommandation de **contrat de composition caméra**
  (source, priorité, borne, ordre) pour éviter les cumuls incontrôlés.
  `REA-PUBLIC` / `REA-INFERRED`.
- **Cohérence des transitions (synthèse source-first).** Intention d'action →
  éligibilité → transition d'état → intention d'animation ; la cible de caméra
  et le placement de rendu sont des étapes de présentation séparées. La caméra
  de présentation ne doit pas servir d'état de collision autoritaire ; garder
  des identifiants de transition stables et tester le lissage à delta variable
  avec contraintes géométriques. `REA-INFERRED` (document transverse).
- **Apex : architecture de recul/visée** (sans valeurs) : recul = pattern +
  ressort + index de tir ; spread dépendant de posture/mouvement/visée ;
  zoom = état temporel avec FOV séparés ; aim assist = filtrage cibles, pull
  ADS, aimant, coefficients, réglages rechargés à part ; `sv_aimassist_exp=0`
  par défaut. `REA-CONFIRMED` (champs), `REA-UNKNOWN` (coefficients, autorité).

## Sources exactes

- `REA-Game:games/mirrors-edge/analysis/05-animation-and-first-person-body.md`
  (§3 springs/contrôles, §4 corps 1P, §5 swan-neck, §6 look-at, §8 limites) ;
  `13-character-rig-and-animation-inventory.md`.
- `REA-Game:games/bodycam/analysis/04-realism-and-immersion.md`,
  `06-render-and-immersion-internals.md`, `14-spatial-audio.md`,
  `README.md`, `metadata.json`.
- `REA-Game:games/the-finals/analysis/12-public-technical-base.md`,
  `13-feel-model.md`, `14-measurement-kit.md`, `15-reference-synthesis.md` ;
  `REA-Game:games/the-finals/tools/measurement/`.
- `REA-Game:games/apex-legends/analysis/15-recoil-spread-ads-and-aim-assist.md`.
- `REA-Game:games/road-to-vostok/analysis/08-claim-summary.md` (FOV viewmodel
  séparé, 7 couches caméra).
- `REA-Game:research/systems/gameplay/combat-transitions-and-camera-coherence.md` ;
  `REA-Game:research/reference-games/godot-engine/analysis/03-camera-spring-arm.md` ;
  `REA-Game:research/systems/rendering/frame-handoff-and-observation.md`.

## Limites

- Aucune mesure de head bob, sway, recul, FOV, latence perçue ou cinétose dans
  REA : seuls des champs/noms ou des modèles de mesure existent.
- Mirror's Edge : pas de topologie du graphe anim, poids des contrôles
  inconnus, pas de mesure runtime ; les paramètres sont des valeurs de 2009.
- Bodycam : install repack non retail vérifiée ; valeurs d'assets non lues ;
  pas de mesure de rendu ; pas de preuve d'occlusion audio (les chaînes
  « occlusion » viennent du rendu).
- The Finals : code protégé — **aucune constante caméra** ; les options
  observées sont celles d'un profil utilisateur (`GameUserSettings.ini`), pas
  des défauts.
- Road to Vostok : rapport historique sans runtime ; ne pas traiter ses choix
  (FOV 50/70, 120 Hz) comme recommandations.
- Synthèses transverses : principes proposés, non validés par un jeu ou un test.

## Implications pour Ostravon

État actuel (`dev` `a8121a8`, `OST-CODE`) : `player/fps_camera_effects.gd`
(`Camera3D`) gère FOV de base 75 / sprint 82 / transition 8, head bob
(intensité 0,015, fréquence 1,7), lissage d'escaliers 0,5, tilt latéral 1,2°
(rate 9), landing dip 0,03 m (vitesse de réf. 9, recovery 8), boost FOV de
glissade 4°, roulis immersif de roulade (poids 1,0, rate 36), FOV de visée 56
et offset réseau ; il se présente comme n'ajoutant que des offsets locaux.
`player/fps_presentation.gd` gère épaule 1P/3P, échange d'épaule (rate 12) et
la vue caméra. `lean_controller.gd` + `lean_cover_probe.gd` gèrent inclinaison
et collision. `systems/gunplay/weapon_visual.gd` cumule sway, recul, kick
caméra, visée et poses procédurales ; `weapon_look_pose.gd` tourne `spine_03` ;
`weapon_config.gd` porte `aim_fov 56`, `weapon_sway 0.012`, `recoil_camera 0.55`,
`aim_recoil_scale 0.30`, `aim_recoil_return 6`, plus des multiplicateurs par
posture. `OST-CODE`.

Plusieurs sources d'offset caméra coexistent dans le contrôleur, la
présentation, le lean, la roulade, les effets de caméra et les armes. Le
dépôt ne documente pas, dans les fichiers lus, un **contrat unique** qui fixe
source, priorité, ordre, bornes et comportement en cas de cumul (glissade +
lean + visée + landing + réseau). C'est exactement l'écart pointé par les
connaissances The Finals/synthèse transitions.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | FOV de sprint/visée/glissade, head bob, tilt, landing dip, lissage escaliers, roulis de roulade, épaule 1P/3P, lean clampé géométriquement, offset de correction réseau, sway/recul procéduraux. `OST-CODE`. |
| Partiellement implémenté | Composition et priorité des offsets caméra ; réglages de confort accessibles ou séparables ; FOV d'arme/viewmodel distinct vérifié ; tests de lissage à delta variable et sous obstruction. |
| Amélioration directement applicable | Écrire un **contrat de composition caméra** (liste ordonnée des contributions, bornes, propriétaire du résultat final, tests de non-cumul), sans modifier les valeurs par défaut. `BRIDGE-PROPOSAL` |
| Expérimentation nécessaire | Trace image par image de la caméra vs capsule (position/rotation/FOV/roll) dans glissade, roulade, lean, tir, atterrissage, réseau ; vérifier l'absence de dépassement/oscillation ; tester la sensibilité aux réglages de présentation. |
| Incompatible avec l'architecture actuelle | Copier le swan-neck dans le contrôleur de collision ; utiliser la caméra de présentation comme source de vérité physique ; ajouter une pile post-process lourde façon bodycam (passes compute multiples) sans budget mesuré. |
| Intéressant à long terme | Pile « bodycam » comme **choix de présentation** entièrement débrayable (grain, lens, shakes) ; FOV d'arme séparé comme standard ; shakes par événements/notifies ; contrat d'accessibilité (réduction des secousses, FOV). |
| Insuffisamment documenté | Valeurs de head bob/sway/recul par référence ; mesures de cinétose ; impact réel des offsets Ostravon sur la jouabilité ; aucune capture/report de mesure reliée au kit The Finals dans les docs lues. |

## Systèmes concernés

- `prototypes/fps-sandbox/player/fps_camera_effects.gd`,
  `player/fps_presentation.gd`, `player/fps_controller.gd` (caméra/lean/offset),
  `player/lean_controller.gd`, `player/lean_cover_probe.gd`,
  `player/character_visual.gd`.
- `prototypes/fps-sandbox/systems/gunplay/weapon_visual.gd`,
  `weapon_look_pose.gd`, `weapon_config.gd`, `gunplay_feedback.gd`,
  `systems/gunplay/sniper_preview_config.tres` ; `systems/lighting/*` pour
  l'atmosphère (hors contrat caméra).
- `prototypes/fps-sandbox/ui/*` crosshair/preferences ; `network/arena_network_avatar.gd`.
- Référence de mesure : `REA-Game:games/the-finals/tools/measurement/`.

## À consulter avant intervention

1. `docs/knowledge/workflows/movement-development.md`
2. `docs/knowledge/domains/gunplay.md`, `locomotion.md`, `animation.md`
3. `player/fps_camera_effects.gd`, `player/fps_presentation.gd`,
   `systems/gunplay/weapon_visual.gd`, `systems/gunplay/weapon_config.gd`,
   `docs/MOBILITY_REFINEMENT.md`, `docs/SNIPER_PREVIEW.md`
4. REA : `games/mirrors-edge/analysis/05` ; `games/bodycam/analysis/04`, `06` ;
   `games/the-finals/analysis/13`, `14`, `15` ;
   `games/apex-legends/analysis/15` ;
   `research/systems/gameplay/combat-transitions-and-camera-coherence.md` ;
   `research/reference-games/godot-engine/analysis/03-camera-spring-arm.md`.

## Expérimentations recommandées (non obligatoires)

- **EXP-CAM-01** — Contrat de composition : inventaire statique des contributeurs
  d'offset caméra ; pour chaque état (marche, sprint, glissade, roulade, lean,
  ADS, atterrissage, correction réseau), calculer la somme des contributions et
  la borne ; produire un test headless qui échoue si une contribution non
  déclarée touche la caméra. Critère : liste exhaustive et test reproductible.
  `BRIDGE-PROPOSAL`.
- **EXP-CAM-02** — Trace de confort : enregistrer caméra/capsule/FOV/roll à
  60 Hz pendant les transitions critiques et vérifier les dépassements, les
  sauts de roll et la vitesse de retour ; à faire relire par un humain (recette
  visuelle) avant tout réglage.
- **EXP-CAM-03** — Réglages de présentation : vérifier que les effets de
  présentation (head bob, tilt, dip, roulis) sont débrayables ou bornés sans
  changer la simulation ; documenter les réglages existants (`player_preferences`,
  `movement_settings_store`) et leurs valeurs par défaut.
