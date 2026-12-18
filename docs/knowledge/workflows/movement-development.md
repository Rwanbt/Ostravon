# Workflow — développement déplacement, caméra et feel

Pour toute mission locomotion, sprint/glissade, saut, posture, traversée,
prédiction réseau de mouvement, caméra ou gun feel.

## 1. Cadrer et protéger les travaux voisins

- Lire `domains/locomotion.md`, `domains/camera.md`, `domains/gunplay.md`,
  `domains/animation.md` et `domains/networking.md` (si réseau).
- Le gun feel, la caméra et le réseau serveur sont des chantiers actifs
  d'Erwan : **ne pas modifier ses fichiers, valeurs par défaut, scènes ou
  branches**. Une mission « préparer des connaissances pour Erwan » produit
  des documents, mesures ou bancs isolés, jamais un changement de gameplay.
- Travailler dans un worktree/branche isolés depuis la base validée ; vérifier
  `git worktree list` et l'état des branches avant d'agir. Ne pas toucher
  `main`/`dev`/serveur DEV.

## 2. Vérifier les sources

- **Locomotion** : `REA-Game:games/titanfall-2/analysis/16-movement-algebra.md`,
  `17-master-movement-order.md`, `14-observed-logic.md`,
  `20-input-grace-and-jump.md`, `08-wallrun-spec.md`, `09-grapple-spec.md` ;
  `games/mirrors-edge/analysis/03`, `04`, `08` ;
  `games/the-finals/analysis/13`, `14` ;
  `games/rogue-company/analysis/07-roll-movement-mode.md` ;
  `games/rainbow-six-siege/analysis/08`, `09` (spec lean inférée) ;
  `games/road-to-vostok/analysis/02` (Godot statique).
- **Caméra/feel** : `games/the-finals/analysis/13-feel-model.md`, `14`, `15` ;
  `games/bodycam/analysis/04`, `06` ;
  `games/mirrors-edge/analysis/05` (§5 swan-neck, FOV 1P) ;
  `games/apex-legends/analysis/15` ; `research/systems/gameplay/combat-transitions-and-camera-coherence.md`.
- **Règle** : les valeurs TF2/Apex/ROB RUN/Mirror's Edge sont des faits de
  design/configuration d'autres jeux, **jamais des cibles à copier** ; The
  Finals ne fournit que le modèle et le kit de mesure. Marquer toute hypothèse.

## 3. Établir la base mesurée avant de modifier

- Lire `player/fps_controller.gd` (enum `State`/`Posture`, constantes, buffers
  `_slide_*`, roulade, endurance, lean, nage), `player/movement_profiles.gd`,
  `movement_settings_store.gd`, `stamina_meter.gd`, `lean_controller.gd`,
  `fps_camera_effects.gd`, `fps_presentation.gd`,
  `network/arena_movement_prediction.gd`, `arena_network_session.gd`,
  `systems/gunplay/gunplay_handling.gd`, `weapon_config.gd`, `weapon_visual.gd`.
- Lire `docs/MOBILITY_REFINEMENT.md`, `docs/PVP_SPRINT.md`, `docs/SNIPER_PREVIEW.md`,
  `labs/movement_lab/*`, `labs/arena_lab/*`, `tests/scenarios.txt` et les tests
  concernés.
- Pour un bogue (ex. transition sprint→glissade) : **écrire d'abord un test/trace
  reproduisant la séquence d'entrées et le tick fautif**, puis constater
  l'échec. Utiliser `--fixed-fps 60` (et 120 si pertinent). Ne pas corriger
  sans cause reproduite.

## 4. Concevoir l'intervention minimale

- **Correction de transition** : vérifier l'ordre des ticks, les buffers
  d'entrée/sortie, les conditions d'armement (`_slide_armed`), les postures et
  les champs répliqués comparés par `ArenaMovementPrediction._matches` (posture,
  sol, hauteur, temps de glissade, endurance). Corriger au plus près de la
  cause ; ne pas retoucher les constantes de vitesse/gravité/saut hors du
  périmètre accepté. Toute modification de contrat réseau exige revue de
  compatibilité de version et coordination avec Erwan.
- **Tolérances d'entrée** : documenter la fenêtre existante par action avant
  d'en ajouter ; tester les cas action indisponible, appui maintenu, appui
  relâché, double appui.
- **Caméra** : préférer un contrat de composition (source, priorité, ordre,
  borne, propriétaire du résultat) et un test de non-cumul/traçabilité avant de
  changer une constante ; conserver des réglages de présentation débrayables ou
  bornés ; ne jamais utiliser la caméra de présentation comme état physique.
- **Gun feel** : caractériser d'abord avec le kit de mesure (premier tir,
  soutenu, dérive, τ de retour, spread par état, blend ADS, latence de
  feedback) ; proposer pattern/ressort/index de tir ou autre idée en **opt-in
  lab**, sans changer les défauts d'arme ni les fichiers d'Erwan.
- **Lean** : la spec R6 est une reconstruction inférée ; conserver les
  invariants (caméra/corps/hitbox/muzzle/origine suivent le même état, clamp
  géométrique, symétrie, coût) dans les tests si le lean est touché.

## 5. Tester

- Tests headless ciblés + régressions mouvement/animation/arme/réseau ;
  lancer `tests/run_all.*` si l'environnement Godot le permet, sinon déclarer la
  limite.
- Pour une modification réseau : sonde locale normale puis dégradée
  (`--rtt 100 --jitter 8 --loss 5` documentés dans `README.md`), vérifier
  corrections, rejeux, convergence et absence de divergence sur les cas limites.
- Mesurer caméra vs capsule/FOV/roll (trace à 60 Hz) et produire un tableau
  avant/après. Toute modification de sensation exige une recette humaine
  (OK/À améliorer/KO/Non testé) ; l'automatique ne prouve pas le feel.

## 6. Documenter et clôturer

- Consigner hypothèses, mesures avant/après, commandes, limites, risques de
  régression et coordination avec Erwan. Mettre à jour la fiche domaine
  seulement si un fait validé change.
- Ne pas publier de contenu privé du Vault. Présenter à Scott avant
  commit/push/merge ; pas de push sans autorisation.
