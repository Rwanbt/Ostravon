# Déplacements des personnages — fiche connaissance

## Connaissances essentielles

- **Titanfall 2 : algèbre et ordre observés dans le code.** L'accélérateur
  `FUN_180160f40` est l'accélération Quake/Source :
  `addspeed = wishspeed - dot(v, wishdir)`, `accelspeed = min(accel*dt, addspeed)`,
  puis branche over-speed qui pousse dans `wishdir` et **borne la norme à
  `max(|v_avant|, wishspeed)` sans perdre la vitesse acquise**. L'ordre maître
  du tick de mouvement est transcrit ; les ConVar livrés donnent des valeurs
  (ex. `sv_maxspeed 320`, `sv_gravity 750`, `sv_friction 4`, `sv_airaccelerate 10`,
  `sv_stopspeed 100` ; slide decel 160/decay 0.85/start 200/stop 125/boost
  150/400 ; wallrun/grapple/mantle/superjump dans les specs). La friction au
  sol reste **ouverte** ; les valeurs sont celles d'un jeu 2016 rapide, pas des
  cibles de feel. `REA-CONFIRMED` (algèbre, ordre, ConVar) ; `REA-UNKNOWN`
  (friction, gardes de state machine).
- **Mirror's Edge : mouvement cinématique par traces, pas de contrôleur
  physique.** 51 classes de moves natifs + 24 moves script ; chaque move porte
  des modificateurs (`SpeedModifier`, `FrictionModifier`, `RedoMoveTime`) et des
  **permissions de chaînage** (`bCheckForGrab`, `bCheckForVaultOver`,
  `bCheckForWallClimb`, …). Une seule primitive de trace (`MovementTrace`,
  flags `0x22CE`/`0x24CE`, résultat de 76 octets) sert toute la géométrie ;
  les volumes physiques servent aux ragdolls. Détection de ledge avec seuil de
  normale 0,707, table de vault par hauteur/vitesse verticale, nœuds de
  traversée authorés dans le niveau et miroir sur le navgraph IA.
  `REA-CONFIRMED` (registres, fonctions, valeurs de config) ; corps virtuels
  des moves et couche script `REA-UNKNOWN`. Leçon : traces déterministes et
  rejouables, architecture « move = donnée ».
- **Apex Legends** : même lignée R5 (commandes `+forward`/`+jump`/`+duck`/…,
  validation de commande encadrée, prédiction, défauts 320/750/4/10/100,
  dispatcher de modes de mouvement, slide/mantle/wallrun/zipline/grapple). La
  formule exacte de marche reste partiellement reconstruite ; la surface
  d'événements prédits existe mais aucun trafic n'est capturé. `REA-CONFIRMED`
  (surfaces), `REA-INFERRED` (algèbre), `REA-UNKNOWN` (autorité runtime).
- **Rainbow Six Siege — lean** : implémentation chiffrée dans `.UBX1` illisible.
  La REA fournit une **reconstruction comportementale inférée** (5 invariants :
  caméra/corps/boîte/muzzle/origine suivent le même état ; clamp géométrique
  serveur ; symétrie ; coût ; pas de peek sans tête exposée) et une
  spécification de design (valeurs proposées, pas celles du jeu). `REA-INFERRED`
  / `REA-PUBLIC` ; ne pas présenter comme architecture observée.
- **Rogue Company — dodge roll** : mode de mouvement custom
  (`KSMOVE_DodgeRoll`), corps dans `K2_UpdateCustomMovement`, courbe de vitesse,
  **cinq timers distincts** (durée, forgiveness, recovery, lockout, cooldown),
  flags de politique, immunité directionnelle par timeline, timeline caméra
  dédiée, sélection de montage par direction. Valeurs et clips bloqués dans
  les paks. `REA-DECLARED` / `REA-UNKNOWN`.
- **The Finals** : code de gameplay protégé — **aucune constante** de mouvement
  n'est récupérée. Apport : prémisse publique de mouvement/destruction côté
  serveur, mobilité par classe (public, non mesuré), abstraction des entrées
  par action (prémisses publiques), et **modèle de mesure du feel** + kit
  (`REA-Game:games/the-finals/tools/measurement/` : `kinematics.py`,
  `recoil.py`, self-test). Grandeurs à
  mesurer : vitesses stables, `t90`, constante d'accélération `τ`, distance de
  freinage, réponse au virage, ratio latéral, contrôle aérien, hauteur de saut,
  `g_up`/`g_down` séparés, décélération/sortie de glissade, latence d'entrée.
  `REA-PUBLIC` / `OST` outil.
- **Road to Vostok (Godot 4.6.1)** : contrôleur `CharacterBody3D` avec chaîne
  `Pelvis → Riser → Head → Bob → Impulse → Damage → Noise → Camera3D`, deux
  collisionneurs debout/accroupi, physique projet à 120 Hz, 137 scripts sans
  RPC. Étude statique historique, **aucune mesure FPS ni runtime**. Guide de
  lecture Godot, pas une architecture à importer.
- **Réseau** : Quake III/Unvanquished/Veloren/Netfox/Apex décrivent des
  patterns de commandes bornées, snapshots, réconciliation ; aucun n'est une
  mesure de latence ou de correction dans Ostravon. `REA-PUBLIC`/source-first.

## Sources exactes

- `REA-Game:games/titanfall-2/analysis/16-movement-algebra.md`,
  `17-master-movement-order.md`, `14-observed-logic.md`,
  `20-input-grace-and-jump.md`, `08-wallrun-spec.md`, `09-grapple-spec.md`,
  `12-wallrun-state-machine.md`, `13-grapple-hook.md`, `README.md` ;
  `REA-Game:research/systems/fps/ostravon-reference-matrix.md`.
- `REA-Game:games/mirrors-edge/analysis/03-gameplay-systems.md`,
  `04-movement-physics-and-collision.md`, `08-tuning-reference.md`,
  `12-integration-readiness.md`.
- `REA-Game:games/apex-legends/analysis/08-fps-command-and-movement.md`,
  `12-movement-algebra.md`, `10-weapons-abilities-and-traversal.md`.
- `REA-Game:games/rainbow-six-siege/analysis/08-lean-mechanic.md`,
  `09-ostravon-lean-spec.md` ; `REA-Game:games/rogue-company/analysis/07-roll-movement-mode.md`.
- `REA-Game:games/the-finals/analysis/12-public-technical-base.md`,
  `13-feel-model.md`, `14-measurement-kit.md`, `15-reference-synthesis.md` ;
  kit `REA-Game:games/the-finals/tools/measurement/`.
- `REA-Game:games/road-to-vostok/analysis/02-architecture-and-persistence.md`,
  `08-claim-summary.md`, `07-unknowns-and-limitations.md`.
- Réseau : `REA-Game:research/systems/netcode/prediction-and-snapshots.md` ;
  `REA-Game:research/reference-games/{quake-iii,unvanquished,veloren,netfox}/`.

## Limites

- **Aucune mesure runtime** dans REA : les « valeurs » sont des défauts de
  configuration ou de constantes lues, pas des courbes observées en jeu.
- Titanfall 2 : dépend de la friction (ouverte), des gardes de state machine et
  des callbacks non tracés ; repack (retail recommandé pour les offsets).
- Apex : algèbre de marche partielle, formules de prédiction non validées.
- R6 lean : valeurs et comportement runtime absents ; la spec est une
  reconstruction, pas une preuve.
- Rogue Company : aucun nombre, aucun clip ; clip/immunité half-closed.
- The Finals : aucune constante, aucun graphe d'animation, aucune mesure
  frame par frame dans le dossier.
- Ostravon : les docs `MOBILITY_REFINEMENT.md` rapportent des mesures du labo
  existant (`OST-DOC`), pas nécessairement re-jouées ici ; ne pas les confondre
  avec des faits REA.

## Implications pour Ostravon

État actuel (`dev` `a8121a8`, `OST-CODE`) : `player/fps_controller.gd` expose
un enum `State` complet (`IDLE`, `WALKING`, `SPRINTING`, `CROUCHED`, `AIRBORNE`,
`SLIDING`, `PRONE`, `LOWERING`, `RISING`, `VAULTING`, `MANTLING`, `DODGE_ROLL`)
et des postures, sources aériennes (`FALL/JUMP/PAD/DIVE`), buffers de glissade
(`_slide_buffer_remaining`, `_slide_pending`, `_slide_armed`,
`_slide_cancel_requested`, `_slide_remaining`, `_slide_velocity`), roulade
(cooldown, dive), endurance, lean, nage expérimentale. `MOBILITY_REFINEMENT.md`
documente saut 4,5 m/s, gravités asymétriques -1,10/-1,80, recharge pendant
postures, endurance 100/200, inclinaison 15°/0,25 m, transitions 0,15/0,12 s.
`network/arena_movement_prediction.gd` : historique 128 entrées, rejeu limité
à 32, tolérances position 0,07 m / vitesse 0,50, offset caméra limité à
0,23 m (reset au-delà 0,80 m), comparaison incluant posture, sol, hauteur,
temps de glissade et endurance. `OST-CODE` / `OST-DOC`.

**Transition sprint → glissade** : le contrôleur possède déjà des buffers
d'entrée/sortie et une réconciliation réseau ; le manque principal identifié
par les connaissances disponibles n'est pas une constante copiée de Titanfall 2
ou de The Finals, mais **une mesure reproductible des courbes et des cas
limites** (entrée, annulation, sortie, sprint maintenu/relâché, pente, réseau).
Le modèle Rogue Company (cinq timers séparés) est utile comme **grille
d'analyse conceptuelle**, pas comme valeurs à porter.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | États/postures complets, glissade avec buffers, roulade, vault/mantle, gravité asymétrique, endurance, lean, prédiction/réconciliation client `ArenaMovementPrediction`, lab Movement, tests headless (341 scénarios déclarés). `OST-CODE`. |
| Partiellement implémenté | Tolérances d'entrée par action à auditer (buffers de saut/glissade) ; composition des transitions de posture ; synchronisation locale↔réseau des états limites ; aucune trace de mesure publiée reliée au kit The Finals dans les docs lues. |
| Amélioration directement applicable | Documenter la machine d'états et les buffers existants ; ajouter des tests de cas limites reproductibles (glissade annulée, saut pendant glissade, relâchement sprint) ; séparer les timers conceptuels (durée/grâce/recovery/lockout/cooldown) dans les tests avant tout réglage. `BRIDGE-PROPOSAL` |
| Expérimentation nécessaire | Mesurer les courbes réelles avec le kit de mesure et/ou un script headless à `fixed_fps` ; comparer avant/après toute modification ; vérifier que client et serveur rejouent exactement la même transition (mêmes ticks, même endurance, même état). |
| Incompatible avec l'architecture actuelle | Importer telles quelles les valeurs Titanfall 2 (échelle 2016, design différent) ; passer à un contrôleur physique rigide ; adopter la destruction comme système de mouvement (The Finals) sans prérequis serveur ; recopier les champs UE de Rogue Company. |
| Intéressant à long terme | Architecture « move = donnée » à permissions de chaînage (Mirror's Edge) pour le parkour ; lean comme état continu clampé serveur (spec R6) si le besoin tactique est confirmé ; prédiction d'événements d'animation (Apex) avec le netcode. |
| Insuffisamment documenté | Friction exacte TF2, formule de marche Apex complète, valeurs R6, tout ressenti/feel mesuré dans les références, mesures de latence perçue ; Ostravon : courbes actuelles mesurées et comparaison avant/après non fournies dans les docs lues. |

## Systèmes concernés

- `prototypes/fps-sandbox/player/fps_controller.gd`,
  `player/movement_profiles.gd`, `player/movement_settings_store.gd`,
  `player/stamina_meter.gd`, `player/lean_controller.gd`,
  `player/lean_cover_probe.gd`, `player/lean_input.gd`,
  `player/fps_parkour_trajectory.gd`, `player/fps_presentation.gd`.
- `prototypes/fps-sandbox/network/arena_movement_prediction.gd`,
  `network/arena_network_session.gd`, `network/arena_network_avatar.gd`,
  `network/arena_snapshot_buffer.gd`.
- Docs : `prototypes/fps-sandbox/docs/MOBILITY_REFINEMENT.md`,
  `docs/PVP_SPRINT.md`, `labs/movement_lab/*`, `tests/`.
- Référence de mesure (hors runtime) : `REA-Game:games/the-finals/tools/measurement/`.

## À consulter avant intervention

1. `docs/knowledge/workflows/movement-development.md`
2. `docs/knowledge/domains/animation.md`, `camera.md`, `networking.md`
3. `prototypes/fps-sandbox/docs/MOBILITY_REFINEMENT.md`, `player/fps_controller.gd`,
   `network/arena_movement_prediction.gd`
4. REA : `games/titanfall-2/analysis/16`, `17`, `14`, `20` ;
   `games/mirrors-edge/analysis/03`, `04`, `08` ;
   `games/the-finals/analysis/13`, `14` ; `games/rogue-company/analysis/07` ;
   `games/rainbow-six-siege/analysis/08`, `09`.

## Expérimentations recommandées (non obligatoires)

- **EXP-LOC-01** — Trace reproductible sprint→glissade→sortie/annulation à
  `fixed_fps 60` (et 120) : enregistrer séquence d'entrées, ticks d'entrée de
  glissade, vitesse par tick, tick de sortie, tick d'annulation, coût
  d'endurance ; comparer avant/après toute proposition. Critère : courbes
  chiffrées, aucune régression des tests existants.
- **EXP-LOC-02** — Rejeu réseau : provoquer une annulation de glissade et un
  relâchement de sprint à des ticks différents client/serveur ; vérifier que
  `ArenaMovementPrediction` converge sous les tolérances actuelles et que
  l'état `SLIDE_TIME`/posture reste cohérent. Documenter les divergences.
- **EXP-LOC-03** — Mesure de feel : appliquer le kit de mesure à des captures
  contrôlées de Movement Lab (vitesses, `t90`, freinage, glissade, latence
  d'entrée) avant de discuter de tout réglage ; ne citer aucune valeur The
  Finals comme cible.
- **EXP-LOC-04** — Audit des tolérances d'entrée : recenser pour chaque action
  (saut, glissade, roulade, vault) la fenêtre de buffer/grâce existante et son
  comportement quand l'action est indisponible ; proposer un tableau de tests
  avant d'ajouter une fenêtre.

## Ressources de principes pour navigation, PNJ et IA (sélection P0 2026-12-22)

Aucun système d'IA ou de navigation complet n'est implémenté dans la V0.2 ; ces
références servent aux futures expérimentations bornées, après cadrage et
coordination :

- **[Game AI Pro](https://www.gameaipro.com/)** — chapitres publics (volumes
  1–3 et Online Edition 2021) : architectures de décision, behavior trees,
  perception/awareness, sélection de position, pathfinding, mouvements de
  groupe et coordination d'escouade. Les chapitres sont gratuits à lire mais
  restent sous copyright (CRC Press/auteurs) : ne pas les redistribuer ni les
  héberger ; citer les chapitres utiles et n'en retenir que des principes.
- **[Red Blob Games](https://www.redblobgames.com/)** — A*, flow field,
  représentation de grilles/graphes, heuristiques et génération de cartes :
  supports pédagogiques pour comparer les approches avant toute implémentation
  Godot (Recast/NavigationServer3D reste le socle natif à vérifier).
- Contraintes : aucun `NavigationAgent3D` dans le code lu, aucune mesure de
  rebake local ni de coût serveur, aucune adoption d'outil ; respecter les
  arbitrages réseau et les travaux d'Erwan. Voir `ROUTING_MATRIX.md` ligne
  Navigation et `GAPS.md`.
