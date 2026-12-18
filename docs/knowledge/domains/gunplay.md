# Gun feel et armes — fiche connaissance

## Connaissances essentielles

- **Apex Legends — modèle déclaré de spread/recul/ADS.** Le binaire expose une
  taxonomie de spread par posture et état (`spread_stand_hip`, `spread_ads`,
  `spread_stand_hip_run`, `spread_stand_hip_sprint`, `spread_crouch_*`,
  `spread_air_*`, `spread_hover_*`, `spread_wallrunning`, `spread_min_kick`,
  `spread_max_kick_*`, `spread_kick_on_fire_*`, `spread_time_to_max`,
  `spread_decay_delay/rate`, `spread_moving_*`, `spread_update_hipfire_in_ads`).
  Le recul expose un pattern déterministe (échelles de base pitch/yaw), un
  kick par tir, un terme ressort/heat qui récupère dans le temps, un index de
  tir qui avance dans le pattern, et une séparation hip/ADS. La visée est un
  état temporel avec FOV monde/viewmodel/lunette et vitesse de déplacement
  séparés. L'aim assist comprend filtrage de cibles, pull ADS, aimant et
  coefficients. **Seuls les champs et une lecture dérivée existent** : aucune
  formule exacte, aucun coefficient, aucune autorité client/serveur prouvée.
  `REA-CONFIRMED` (noms de champs/classes), `REA-INFERRED` (modèle).
- **Titanfall 2 — les armes sont un schéma de données.** Table de champs de
  48 octets ; fichiers `scripts/weapon_manifest.txt` / `scripts/weapons/%s`
  (noms tels que lus dans la source REA), champs de damage banded
  (near/far/very-far, headshot, armure), melee (range, cone, lunge time,
  cibles), offsets viewmodel ADS, munitions/régénération. Schéma distinct des
  class-settings de mouvement. Les valeurs sont celles d'un jeu 2016, pas des
  cibles de feel. `REA-CONFIRMED` (structure, noms de champs), `REA-UNKNOWN`
  (valeurs de gameplay utilisées en runtime).
- **ROB RUN — valeurs scalaires de vue d'arme (46 armes).** Données lues dans
  un bundle Unity : `WeaponShotCameraViewDescription` (roll/FOV kick, amplitude,
  attack/decay), `WeaponRecoil` (bornes, seuils, échelles aléatoires, durée
  d'attaque, délai de décroissance, easing), `WeaponSpreadViewDescription`
  (min/max hip/aim/move/air, accumulation par tir, attack/decay). Les tiers
  d'une même famille partagent souvent les mêmes valeurs. C'est une **source
  de taxonomie de champs et de granularité**, pas une cible d'équilibrage à
  copier. `REA-VERIFIED_LOCAL` (données d'assets), pas de runtime.
- **The Finals — mesurer avant de régler.** Quantités proposées :
  premier tir (`first-shot kick`), tir soutenu, dérive cumulée, alternance
  horizontale, constante de retour `τ`, spread par posture (idle/walk/sprint/
  crouch/slide/air), temps de blend ADS, spread en fonction du progrès ADS,
  latence de feedback de touche, phases de rechargement. Le kit
  `recoil.py`/`kinematics.py` s'auto-teste. Aucune constante du jeu n'est
  récupérable (code protégé) ; les options d'entrée (toggle/hold par action) et
  la séparation présentation/gameplay sont des prémisses publiques.
  `REA-PUBLIC` / outil REA.
- **Autres apports** : Mirror's Edge — springs d'arme amortis à paliers,
  `SkelControlRecoil`, overrides d'animation par move (`FireAnimSeqName`,
  `ReloadAnimSeqName`) ; Bodycam — FOV d'arme séparé, optiques comme chaîne de
  rendu dédiée (buffers, dispersion, highlights), classes de rôles
  d'attachements, balistique par surface (décals + physmats par matériau) ;
  Delta Force — `AWeaponBase` (1 021 membres), offsets de pièces, mag IDs,
  traces bloquant l'ADS, accumulateur de recul (noms seulement). Aucune de ces
  références n'est une mesure de « gun feel » humain.
- **Règle de transfert** : les patterns, formules et valeurs sont des choix de
  conception ; les nombres des jeux ne se copient pas. Une sensation se mesure
  et se recette humainement.

## Sources exactes

- `REA-Game:games/apex-legends/analysis/15-recoil-spread-ads-and-aim-assist.md` ;
  `13-weapon-fire-and-projectiles.md` ; `10-weapons-abilities-and-traversal.md`.
- `REA-Game:games/titanfall-2/analysis/18-weapons-and-damage.md` ;
  `11-class-settings-schema.md` ; `README.md`.
- `REA-Game:games/rob-run/inventory/weapon-view-values.json` ;
  `REA-Game:games/rob-run/analysis/09-extracted-data-and-code-linking.md`.
- `REA-Game:games/the-finals/analysis/13-feel-model.md`,
  `14-measurement-kit.md`, `12-public-technical-base.md` ;
  `REA-Game:games/the-finals/tools/measurement/recoil.py`,
  `kinematics.py` (dossier `REA-Game:games/the-finals/tools/measurement/`).
- `REA-Game:games/mirrors-edge/analysis/05-animation-and-first-person-body.md`
  (§3 springs/contrôles) ; `03-gameplay-systems.md` (overrides par move).
- `REA-Game:games/bodycam/analysis/04-realism-and-immersion.md`,
  `06-render-and-immersion-internals.md`, `08-weapons-attachments-and-audio.md` ;
  `REA-Game:games/delta-force/analysis/04-weapons-and-attachments.md` ;
  `REA-Game:games/delta-force/analysis/14-ballistics-armor-and-attachments.md`.

## Limites

- **Aucune mesure humaine de gun feel, aucune latence perçue, aucun test
  de hit feedback** dans REA.
- Apex : coefficients et formules de recul/spread/ADS/aim assist absents ;
  autorité inconnue ; `sv_aimassist_exp=0` est un défaut livré, pas une mesure.
- Titanfall 2 : valeurs d'un jeu 2016 ; aucune observation runtime ; les
  annotations doivent être vérifiées dans la source avant citation.
- ROB RUN : 46 armes aux valeurs partiellement redondantes, aucune observation
  en jeu ; les nombres décrivent ce build, pas une recommandation.
- The Finals : aucun constant, aucun graphe ; le kit n'a pas été exécuté sur
  des captures réelles dans la REA (self-test synthétique seulement).
- Bodycam/Delta Force : noms/architecture, pas de valeurs ; repack pour Bodycam.
- Aucune REA ne documente le « poids » des animations d'arme, le sway lié à la
  respiration ou la synchronisation son/image d'un jeu de façon mesurée.

## Implications pour Ostravon

État actuel (`dev` `a8121a8`, `OST-CODE`/`OST-DOC`) : le gunplay est
**data-driven** via `systems/gunplay/weapon_config.gd` (ressources
`pistol_config.tres`, `p90_config.tres`, `sniper_preview_config.tres`) :
durées holster/draw, offsets muzzle hip/ADS, cadence, recul vertical/horizontal
et retour, `aim_speed`, `aim_fov 56`, `scope_zoom`, `weapon_sway 0.012`,
`recoil_camera 0.55`, `aim_recoil_scale 0.30`, multiplicateurs par zone,
falloff (15–50 m), profil projectile, **spread de base/ADS/par tir/limite/
récupération** et **multiplicateurs idle/moving/sprint/crouch/slide/prone/air**
pour spread/recul/sway/stabilité. `gunplay_handling.gd` gère l'état ADS,
l'avance, le calcul de spread, l'échantillonnage de direction, l'enregistrement
des tirs et les multiplicateurs de posture. `weapon_runtime.gd`
(`GunplayWeapon`) porte les slots pistolet/SMG/sniper, la munition, le buffer
de détente 0,10 s, les signaux de tir/rechargement/équipement, l'attache au
manager de projectiles et les statistiques. `weapon_visual.gd` pilote les poses
(hip offset, tir 0,21 s, mêlée 0,32 s, frappe avec beat de contact 0,39, swap
dip, aim blend), le recul, le kick caméra, le sway et les mains. Les configs
sniper et le système de réticules sont documentés séparément
(`docs/SNIPER_PREVIEW.md`, `crosshairs.md`). `gunplay_feedback.gd` gère flash
0,045 s, impacts 0,19 s, pool 8 impacts/32 marques 6 s/16 traceurs 2,2 m,
polyphonie 12, voix spatiales et acoustique expérimentale (A1–A3.7 dans le
changelog). `systems/ballistics/*` ajoute des profils de projectiles simulés
solo/réseau expérimental. `OST-CODE`/`OST-DOC`.

**Coordination Erwan** : le gun feel et la caméra sont ses chantiers actifs.
Toute proposition doit rester documentaire ou isolée dans un lab de test, sans
modifier ses fichiers, ses valeurs par défaut ni les scènes actuelles.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | Configs d'arme data-driven, modèle de spread par posture, recul/retour, sway, caméra kick, ADS avec FOV séparé, pools de feedback, audio spatial/acoustique expérimental, ballistique projectile, réticules, tests headless. `OST-CODE`. |
| Partiellement implémenté | Pattern déterministe + ressort + index de tir (Apex) : présence/absence exacte à vérifier dans `gunplay_handling.gd` avant proposition ; blend de spread pendant ADS ; continuité des phases de rechargement ; mesure objective des courbes actuelles. |
| Amélioration directement applicable | Produire un **inventaire de grandeurs** à partir du kit The Finals (premier tir, tir soutenu, dérive, retour τ, spread par état, blend ADS, latence feedback) et un test de caractérisation des configs actuelles **sans changer les valeurs**. `BRIDGE-PROPOSAL` |
| Expérimentation nécessaire | Banc isolé comparant recul aléatoire/patron+ressort+index (Apex), opt-in uniquement ; vérifier si un pattern déterministe améliore la lisibilité et la prévisibilité sans casser le ressenti ; recette humaine à l'aveugle. |
| Incompatible avec l'architecture actuelle | Recopier les coefficients ou tables des jeux ; imposer l'aim assist comme mécanique de base (décision de game design) ; ajouter la pile optique multi-buffer Bodycam sans budget GPU ; changer les armes d'Erwan pendant ses chantiers. |
| Intéressant à long terme | Recul = pattern + ressort + index (Apex) paramétrable ; schéma d'arme data-driven unique (Titanfall 2) ; optiques à rendu dédié (Bodycam) ; latence de feedback instrumentée ; séparation des effets de présentation. |
| Insuffisamment documenté | Formules exactes et coefficients d'Apex ; valeurs de ROB RUN non transposables ; aucune mesure de gun feel des références ; aucune mesure objective des armes Ostravon dans les docs lues. |

## Systèmes concernés

- `prototypes/fps-sandbox/systems/gunplay/weapon_config.gd`,
  `weapon_runtime.gd`, `weapon_visual.gd`, `weapon_look_pose.gd`,
  `weapon_input.gd`, `gunplay_handling.gd`, `gunplay_feedback.gd`,
  `gunplay_low_pose.gd`, `primary_hand_pose.gd`, `support_hand_pose.gd`,
  `upper_body_pose.gd`, `strike_body_pose.gd`, `hitscan.gd`, `melee.gd`,
  `ammunition.gd`, `recorded_audio.gd`, `lab_spatial_audio.gd`,
  `lab_acoustic_*.gd`, `lab_early_reflections.gd`, `lab_occlusion_voice.gd`.
- `prototypes/fps-sandbox/player/fps_camera_effects.gd`,
  `player/fps_presentation.gd`, `systems/gunplay/*.tres`,
  `systems/ballistics/*`, `ui/*` (réticules/HUD), `network/*` (équipement/tirs),
  `labs/gunplay_lab/*`, `labs/arena_lab/*`, `tests/*`.
- Docs : `prototypes/fps-sandbox/README.md`, `crosshairs.md`,
  `docs/SNIPER_PREVIEW.md`, `docs/PVP_SPRINT.md`, `docs/MOBILITY_REFINEMENT.md`,
  `CHANGELOG.md`.

## À consulter avant intervention

1. `docs/knowledge/workflows/movement-development.md`
2. `docs/knowledge/domains/camera.md`, `animation.md`, `character-rigging.md`
3. `systems/gunplay/weapon_config.gd`, `gunplay_handling.gd`,
   `weapon_runtime.gd`, `weapon_visual.gd`, `gunplay_feedback.gd` et les
   `.tres` d'arme ; docs réticules/sniper ; état des travaux d'Erwan
4. REA : `REA-Game:games/apex-legends/analysis/15-recoil-spread-ads-and-aim-assist.md`,
   `13-weapon-fire-and-projectiles.md` ;
   `REA-Game:games/titanfall-2/analysis/18-weapons-and-damage.md`,
   `11-class-settings-schema.md` ;
   `REA-Game:games/rob-run/inventory/weapon-view-values.json` ;
   `REA-Game:games/the-finals/analysis/13-feel-model.md`,
   `14-measurement-kit.md` ; kit `REA-Game:games/the-finals/tools/measurement/`.

## Expérimentations recommandées (non obligatoires, à coordonner avec Erwan)

- **EXP-GUN-01** — Caractérisation sans modification : relevé automatique des
  grandeurs du kit The Finals sur les configs actuelles (chaque arme × posture
  × ADS) ; produire un rapport avant/après toute proposition. Critère :
  reproductible et chiffré.
- **EXP-GUN-02** — Tests de continuité : vérifier les transitions
  tir→rechargement→sprint, tir→ADS, changement d'arme, mêlée et équipement,
  en solo et en réplication ; utiliser les matrices de tests existantes
  (`weapon_*`, `gunplay_*` dans `tests/`).
- **EXP-GUN-03** — Pattern déterministe expérimental (opt-in lab, aucun
  changement de défaut) : configurer pattern + ressort + index de tir sur une
  arme de test, mesurer la courbe cumulée et la constante de retour, comparer
  au modèle actuel avec protocole humain aveugle.
- **EXP-GUN-04** — Latence de feedback : instrumenter le délai tir → flash →
  son → marque/impact dans le lab et documenter les valeurs mesurées ; ne pas
  optimiser à l'aveugle.
