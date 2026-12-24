# Réseau, autorité et persistance — fiche connaissance

## Connaissances essentielles

- **Valheim — ZDO et autorité propriétaire-local.** Entités `ZDO` avec
  `ZDOID(UserID, ID)`, données typées par hash de nom, révisions
  `OwnerRevision`/`DataRevision`. `ZDOMan` attribue/réattribue la propriété
  **par localité toutes les 2 s** (`ReleaseNearbyZDOS` selon la zone active des
  pairs) ; le propriétaire courant calcule support, santé et destruction puis
  diffuse RPC ciblés (`RPC_HealthChanged`, `RPC_CreateFragments`) ; les deltas
  sont envoyés par lots sur un créneau de 0,05 s avec budget de file
  d'envoi (2 048–10 240 octets). `ZNetScene` crée/détruit les instances à 30 Hz.
  Sauvegarde par chunks sales, `.db`/`.fwl`, version monde 42 / réseau 42 ;
  **seul le score scalaire `support` est persisté, pas le graphe d'adjacence**.
  Aucun trafic capturé ni latence. `REA-CONFIRMED` (code) ; risque d'autorité
  client explicitement noté, inadapté à un MMO autoritaire. `REA-INFERRED`.
- **Sons of the Forest — sauvegarde ordonnée, anticipation par action id.**
  Sauvegarde en **32 documents versionnés** avec ordre d'exécution
  (`ExecutionOrder`) et migrations ; `RuntimeStructureDatabase` implémente 7
  upgrades (version 0 → patch 16). Les liens de structures sont des tableaux de
  largeur fixe par `TypeID`. La construction utilise
  `LocallyAnticipatedStructures` + rejet `FreeFormStructureRejected` par
  identifiant d'action : l'anticipation est un objet avec cycle de vie, pas un
  flag caché. Le proxy réseau de chute déclare 4 sections avec drapeaux de
  rupture possédés par le serveur. Le découpage Bolt event/blob/command est
  observé dans les déclarations, sans capture de trafic ni protocole.
  `REA-VERIFIED_LOCAL` (sauvegarde/métadonnées), `REA-DECLARED`.
- **Apex Legends — architecture de commandes/prédiction et canaux.**
  Validation bornée des trames de commande utilisateur, défauts de prédiction,
  `netchan_t` avec flux fiables/non fiables/voix/envoi, LiveAPI 77 messages
  protobuf, API d'observation événementielle, événements d'animation prédits
  avec « ready time » validé serveur. Aucune capture, aucune règle d'autorité
  runtime, aucun format de fil gameplay prouvé. `REA-CONFIRMED` (surfaces),
  `REA-UNKNOWN` (sémantique runtime).
- **ROB RUN** : surface de transport/prédiction et schéma de réplication
  déclarés (UDP/ENet + Kefir, snapshots/diffs, ack input) ; aucun runtime.
  `REA-DECLARED`.
- **Sources-first de référence (plages ciblées, pas de runtime)** :
  Quake III (usercmd, snapshots delta, netchan) ; Unvanquished (prédiction
  incrémentale, restauration d'état sauvegardé) ; Veloren (ticks serveur,
  abonnements de région, flux priorisés) ; Netfox (rollback, historique/fusion,
  réconciliation, pertes) ; GameNetworkingSockets (backpressure file d'envoi,
  fiable/non-fiable, lanes, batching, télémétrie) ; Nakama/Orléans/Open Match
  (boucles autoritaires bornées, files, ordonnancement) ; SpacetimeDB
  (transactions/durabilité). `REA-PUBLIC`/source-first ciblé.
- **Principe transverse de transaction** : distinguer **requête, vérification de
  politique, mutation, notification de présentation, acquittement durable** ;
  revalider quand les conditions du monde changent ; gérer acceptation
  partielle, sources/puits explicites, annulation ; un aperçu n'est pas une
  autorité. `REA-INFERRED`.
- **Snapshot transverse** : Quake III/Unvanquished = commandes + prédiction +
  réconciliation ; Veloren = autorité hybride, abonnements de région avec flou ;
  Rob Run = modèle de prédiction + ack. Leçons stables : borner les files,
  séparer les canaux, méfiance envers l'autorité client. Aucune mesure runtime
  dans le dossier.

## Sources exactes

- `REA-Game:games/valheim/analysis/05-persistence-and-networking.md`,
  `09-structural-integrity.md` (§4, §8-9), `03-gameplay-systems.md` ;
  `REA-Game:games/sons-of-the-forest/analysis/14-runtime-persistence-and-networking.md`,
  `11-construction-architecture.md`, `16-reusable-mechanisms.md` (M11, M12),
  `18-timber-lifecycle.md`, `21-plans-persistence-and-scale.md`.
- `REA-Game:games/apex-legends/analysis/05-networking-and-backends.md`,
  `04-gameplay-and-liveapi.md`, `09-animation-and-predicted-events.md`,
  `08-fps-command-and-movement.md`, `README.md`.
- `REA-Game:games/rob-run/analysis/06-networking-and-prediction.md` ;
  `REA-Game:games/the-finals/analysis/15-reference-synthesis.md` (prémisse
  serveur-autoritaire publique).
- Synthèses : `REA-Game:research/systems/netcode/prediction-and-snapshots.md`,
  `remote-reference-comparison.md`, `synchronization-and-transaction-boundaries.md` ;
  `research/systems/economy/resource-custody-and-construction.md`.
- Références : `quake-iii/`, `unvanquished/`, `veloren/`, `netfox/`,
  `game-networking-sockets/`, `nakama/`, `orleans/`, `open-match/`,
  `spacetimedb/` (index).

## Limites

- **Aucune capture réseau, mesure de latence, perte, gigue, bande passante ou
  comportement de réconciliation** dans REA, pour aucun jeu.
- Valheim : modèle propriétaire-local, pas une référence d'autorité serveur
  MMO ; comportement de contention/anti-triche non observé.
- SOTF : protocole Bolt non capturé ; ordre exact des événements de cascade et
  de sauvegarde non observé.
- Apex/The Finals : code gameplay protégé ou non exécuté ; les surfaces LiveAPI
  ou prémisses publiques ne prouvent pas l'autorité réelle.
- Aucune source REA ne fournit un protocole de transport à copier pour Godot.

## Implications pour Ostravon

État actuel (`dev` `a8121a8`, `OST-CODE`/`OST-DOC`) :

- `network/arena_movement_prediction.gd` : historique de 128 entrées, rejeu
  limité à 32, tolérances position 0,07 m / vitesse 0,50, `_matches` compare
  posture, sol, hauteur, temps de glissade et endurance ; offset de correction
  caméra borné 0,23 m (reset au-delà 0,80 m). `arena_network_session.gd`,
  `arena_network_avatar.gd`, `arena_snapshot_buffer.gd`,
  `arena_projectile_ghosts.gd`, `arena_duel_state.gd`, `arena_version_gate.gd`,
  `multiplayer_lab.gd`, `server_launch_config.gd`, `server_probe.gd`,
  `server_tick_monitor.gd`.
- Docs : `PVP_SPRINT.md` (serveur autoritaire Arena Lab, port LAN, version
  0.6.4.3, refus de clients incompatibles, sonde `--probe`, `TICK_STATS`
  P50/P95/P99 toutes les 10 s) ; `README.md` (projectiles réseau
  expérimentaux : le serveur choisit le mode, événements fiables distincts
  départ/résultat, le client extrapole une représentation visuelle sans
  dégâts, ids de projectile/vie contre doublons ; limites : pas de prédiction
  avant accusé de départ, pas de compensation de latence par historique, pas
  de physique monde persistante en réseau, pas de destruction structurelle) ;
  `CHANGELOG.md` (serveur : au plus une commande par tick, réserve de
  rattrapage 15 ticks ; client en pause ne bouge plus ; états roulade/glissade/
  inclinaison/endurance répliqués ; garde-fous UI/équipement).
- Le commerce et la survie primitive sont **solo uniquement** dans les docs lus ;
  la carte multijoueur n'instancie ni marchand ni survie primitive. La
  construction P0.1.6.1 n'a ni ressources, ni persistance, ni réseau. La
  récolte/autorité réseau est un chantier d'Erwan (#91) : ne pas modifier ses
  branches/worktrees ni le serveur DEV ; les contrats construction doivent s'y
  adapter sans créer un second vocabulaire.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | Prédiction/réconciliation de mouvement (`ArenaMovementPrediction`), buffer de snapshots, mode projectiles serveur + ghosts clients, porte de version, serveur dédié/`--probe`/`TICK_STATS`, réplication de plusieurs états de posture/endurance/inclinaison selon le changelog, tests réseau locaux. `OST-CODE`/`OST-DOC`. |
| Partiellement implémenté | Vocabulaire commun commandes/révisions/rejeux entre mobilité, récolte, construction et inventaire ; persistance du monde ; réplication des objets actifs ; événements prédits d'animation ; gestion d'intérêt/streaming réseau. |
| Amélioration directement applicable | Documenter le contrat existant de commande/révision/idempotence avant d'y brancher la construction ou la récolte ; ne jamais créer un second transport ni une seconde autorité ; ajouter des tests de rejeu/doublons sur les états de mouvement déjà prédits. `BRIDGE-PROPOSAL` |
| Expérimentation nécessaire | Mesurer le serveur local avec les options de sonde existantes (`--rtt`, `--jitter`, `--loss` de `run_arena_network_probe.*`) ; tester rafales, doublons, commandes d'un ancien cycle après reconnexion ; concevoir un test de frontière transactionnelle (récolte/craft/construction) côté serveur **dans un banc isolé**, sans toucher #91. |
| Incompatible avec l'architecture actuelle | Autorité propriétaire-local Valheim pour un monde MMO ; faire confiance au client pour support/santé/inventaire/prix ; protocole Bolt/Photon/Netchan copié ; ajouter un stockage non versionné ou une sauvegarde par parcours d'UI ; modifier les travaux réseau d'Erwan. |
| Intéressant à long terme | Frontières de transaction explicites (requête→politique→mutation→notification→ack durable) ; snapshots delta/rollback (Quake III/Unvanquished/Netfox) ; abonnements de région et flux priorisés (Veloren) ; séparation fiable/non-fiable/voix (Apex) ; API d'observation événementielle ; persistance chunkée + identité stable. |
| Insuffisamment documenté | **Toute mesure runtime** (latence, perte, bande passante, corrections) ; aucun protocole capturé ; aucune mesure de la prédiction Ostravon dans les docs lus ; protocole de récolte #91 non audité (hors périmètre). |

## Systèmes concernés

- `prototypes/fps-sandbox/network/*` (voir liste ci-dessus),
  `player/fps_controller.gd` (`capture_network_motion`/`restore_network_motion`),
  `labs/arena_lab/*`, `labs/movement_lab/*`, `labs/world_lab_v02/MULTIPLAYER.md`.
- `prototypes/fps-sandbox/systems/merchant/*` (solo), `systems/crafting/*`,
  `systems/harvesting/*` (transactions locales), `systems/inventory/*`.
- Docs : `PVP_SPRINT.md`, `README.md` §Multijoueur expérimental,
  `CHANGELOG.md`, `labs/world_lab_v02/MULTIPLAYER.md`,
  `docs/adr/0001-pull-deployment.md`, `0002-branch-workflow-and-protection.md`.
- Travaux Construction (branches `exp/construction-*`) : contrats calques et
  identités en cours, sans couplage réseau actuel.

## À consulter avant intervention

1. `docs/knowledge/workflows/movement-development.md` ou workflow du domaine
2. `docs/knowledge/domains/locomotion.md`, `inventory.md`,
   `construction.md`, `harvesting.md`
3. `network/arena_movement_prediction.gd`, `arena_network_session.gd`,
   `PVP_SPRINT.md`, `README.md` §Multijoueur expérimental
4. REA : `games/valheim/analysis/05`, `09` ;
   `games/sons-of-the-forest/analysis/14`, `16` ;
   `games/apex-legends/analysis/05` ;
   `research/systems/netcode/prediction-and-snapshots.md`,
   `synchronization-and-transaction-boundaries.md`.

## Expérimentations recommandées (non obligatoires)

- **EXP-NET-01** — Mesure de robustesse : sonde réseau locale avec RTT 100 ms,
  jitter 8 ms, perte 5 % (options documentées dans `README.md`), puis variantes ;
  consigner corrections, rejeux, p95/p99 CPU, bande passante, échecs. Critère :
  rapport chiffré reproductible, aucune modification des valeurs de jeu.
- **EXP-NET-02** — Cas limites de commandes : paquet dupliqué, retardé,
  réordonné, ancien cycle après reconnexion, pause client ; vérifier qu'aucune
  commande n'est rejouée deux fois et que l'état reste borné.
- **EXP-NET-03** — Frontière transactionnelle (banc isolé) : simuler un serveur
  autoritaire recevant « récolter »/« craft »/« poser » avec changement de
  monde ou double envoi ; vérifier conservation et idempotence. Ne pas brancher
  dans le jeu ni dans #91 avant décision et coordination Erwan.
- **EXP-NET-04** — Sauvegarde versionnée : prototyper un document de sauvegarde
  par sous-système avec version + fonction de migration, tester un aller-retour
  et un refus de version inconnue.

## Ressources de principes réseau (sélection P0 2026-12-22)

- **[Gaffer On Games](https://gafferongames.com/)** — articles de référence sur
  le netcode : UDP/TCP, fiabilité/ordre, sérialisation, compression de
  snapshots, interpolation, prédiction/réconciliation, physique réseau,
  déterminisme flottant et timestep fixe. À consulter pour formuler des
  questions et protocoles de test ; aucun code ni valeur n'est intégré.
- Contraintes : respecter les décisions réseau existantes, la frontière
  d'autorité serveur et les responsabilités d'Erwan ; aucune modification du
  transport, du protocole #91 ni des prédictions actuelles sans mandat et sans
  mesures reproductibles.
