# Animation — fiche connaissance

## Connaissances essentielles

- **Mirror's Edge : l'état d'animation dérive du mouvement.** Il n'existe pas
  de seconde machine à états de haut niveau : les nœuds d'animation interrogent
  le `move` actif du pawn (`UTdAnimNodeState`, `MovementState`, `BlendList`,
  `InAir`, `AgainstWallState`, `AimNodeState`). 54 classes de nœuds natifs +
  quelques nœuds script ; seuils de blend et temps d'entrée/sortie **authurés**
  dans `DefaultAnimation.ini` (ex. `WalkVel 200`, `RunVel 380`,
  `RunAccToRunVel 550`, `FullSprint 700`, `IntoRunBlendTime 0,5 s`).
  `REA-CONFIRMED` (noms, enregistrements, paramètres) ; graphe/poids
  `REA-UNKNOWN`.
- **Couche procédurale séparée.** Mirror's Edge expose 11 classes de contrôles
  squelette : `TdSkelControlAim1p`, `FootPlacement`, `Limb` (IK deux os),
  `LookAt`/`HeadAim`, `AgainstWall`, familles de springs (`Spring`, `SimpleSpring`,
  `LazySpring`) pour le sway d'arme, `Recoil`, `Random`. Les springs sont des
  ressorts amortis à paliers (yaw/pitch/roll limités, vitesses et limites
  d'interpolation) — modèle de « masse sur ressort », pas solveur physique.
  `REA-CONFIRMED`.
- **Les notifies de contact sont des données.** Trois mille quatre cent
  soixante-neuf `AnimSequence` dans 123 paquets ; 259 séquences dans le set
  joueur 3P non armé, 227 notifies (pas par état et par surface, sons, contacts
  mains soft/medium/hard/fast). Les notifies sont des objets sérialisés, pas de
  simples chaînes. `REA-CONFIRMED` (inventaire de paquets) ; comportement
  d'exécution `REA-UNKNOWN`.
- **Apex Legends** expose une surface d'animation événementielle : **1 030
  activités** (`ACT_*`, dont 351 `ACT_MP_*`, 216 `ACT_VM_*`), transitioneur de
  séquences en couches + overlays, pose parameters, requêtes d'os/attachments,
  et **événements d'animation prédits** avec « ready time » validé serveur.
  Noms et champs seulement ; aucun graphe, poids ni formule. `REA-DECLARED`.
- **Delta Force** utilise une pile UE5 déclarée : PoseSearch motion matching
  (avec 51 BlendSpace résiduels), poses snapshot (28 bases + 4 sous-poses), foot
  IK, turn-in-place, upper body en couches, correction IK main gauche séparée
  1P/3P, LOD/URO d'animation. `REA-DECLARED` (noms de classes/enums).
- **Autres références utiles (source-first, pas des jeux complets)** :
  - O3DE : priorités de transition, pile de transitions interruptibles,
    composition de poses, synchronisation de vitesse de lecture, passes bornées.
  - Motion Matching (Daniel Holden) : features de pose/trajectoire (positions et
    vitesses des pieds, vitesse du bassin, trajectoire future), poids par
    groupe, recherche hiérarchique, coût de transition et exclusion de frames.
  - ozz-animation : échantillonnage compressé, structure SoA,
    local-to-model hiérarchique.
  - Rogue Company : montage choisi par direction + override par skin, notifies ;
    clips bloqués. Bodycam : ABP par arme + shakes déclenchés par notifies.
  `REA-PUBLIC`/source-first ciblé, aucune validation runtime.
- **Ce qui n'est pas documenté par les REA** : intégration « outil tenu +
  locomotion » (masques, blending, synchronisation des pas) — aucune REA ne
  fournit de solution chiffrée ou de référence implémentée pour Ostravon.

## Sources exactes

- `REA-Game:games/mirrors-edge/analysis/05-animation-and-first-person-body.md`
  (état dérivé du move, nodes, blend thresholds, springs, 1P) ;
  `13-character-rig-and-animation-inventory.md` ; `14-animation-package-data.md` ;
  `15-animation-clip-data.md` ; `16-hierarchy-and-notify-timing.md`.
- `REA-Game:games/apex-legends/analysis/09-animation-and-predicted-events.md`.
- `REA-Game:games/delta-force/analysis/20-animation-system.md`.
- `REA-Game:games/rogue-company/analysis/06-animation-pipeline.md` ;
  `REA-Game:games/bodycam/analysis/04-realism-and-immersion.md`.
- Références distantes : `research/reference-games/o3de/analysis/01-systems.md` ;
  `motion-matching/analysis/01-systems.md` ; `ozz-animation/analysis/01-systems.md`.
- Synthèses : `research/systems/runtime/runtime-presentation-and-navigation.md` ;
  `research/systems/gameplay/traversal-progression-and-event-lifecycle.md`.

## Limites

- Aucune observation runtime : pas de mesure de blending, de foot sliding, de
  latence d'événement ni de coût d'animation.
- Mirror's Edge : pas de topologie complète du graphe, ni de poids de blends ;
  `TdGame.u` (29,3 Mo) reste illisible.
- Apex : formules/coefficients d'événements prédits, de synchronisation et de
  masques inconnus ; Delta Force : noms seulement, aucune valeur.
- Rogue Company : clips et tables de montage bloqués ; Bodycam : Blueprints non
  exécutés.
- Les mesures Ostravon (RGB MoCap, clip `mining_pickaxe_v01`, masque haut du
  corps) sont des résultats **locaux** (worktrees non suivis), pas des faits
  REA ; la recette visuelle humaine n'est pas faite.

## Contexte — futures expérimentations Action Forge et Mesh to Motion (non validés)

État au 2026-12-18 : ces deux noms de candidats sont mentionnés pour de futures
expérimentations ; aucune spécification technique, licence, mesure, ni
implémentation n'a été trouvée dans REA-Game, le dépôt Ostravon ou les notes
publiques consultées (seule une note d'idée privée du Vault existe, non
recopiée). **Ils ne sont pas validés et ne doivent pas être présentés comme une
solution ni utilisés comme dépendance avant leur expérimentation.** Leur
périmètre exact (édition d'actions, transfert de mouvement, animation
procédurale, autre) reste à formaliser par leurs porteurs.

Contexte de préparation à fournir avant tout essai :

- **Question et périmètre** : quel problème précis (ex. produire/composer une
  action, transférer un mouvement, réduire le coût de création ou de retarget)
  chacun est censé résoudre, et quelles alternatives existantes il compare.
- **Entrées/sorties** : formats acceptés/produits, unités, squelettes cibles
  (Quaternius 65 os, Human Foundation 53 os), compatibilité Godot 4.7.2 et
  Blender, conventions de nommage et de pistes.
- **Licences et provenance** : licence du code, des poids/modèles, des données
  et des sorties ; aucun asset propriétaire de jeu ; revue humaine avant
  distribution (voir KB-14).
- **Critères mesurables contre le pipeline actuel** : capture RGB MoCap 1.0.1 +
  GEM-X → BVH SOMA Native77 → retarget bind-space → GLB Godot → `AnimationTree`
  + masque. Comparer sur une même prise/clip : erreur angulaire par os, écart
  des mains/extrémités, continuité de boucle, contact des pieds, artefacts
  doigts/intersections, temps de production, coût CPU/GPU, facilité de mise en
  œuvre.
- **Protocole isolé** : un clip de référence, une sortie produite dans un
  worktree/lab séparé, comparaison chiffrée et recette visuelle humaine
  (OK/À améliorer/KO/Non testé), décision humaine go/no-go ; aucune intégration
  dans le gameplay, les assets existants ou le pipeline de production avant
  validation.
- **Risques d'interprétation** : confondre nom d'outil et preuve, supposer des
  capacités non documentées, sous-estimer les licences ou le coût d'intégration,
  ou dégrader la qualité de contact par rapport au retarget bind-space actuel.

## Implications pour Ostravon

État actuel (`dev` `a8121a8`, `OST-CODE`/`OST-DOC`) :
`player/character_visual.gd` construit un `AnimationTree` avec
`AnimationNodeTransition`, `AnimationNodeTimeScale`, `AnimationNodeTimeSeek` ;
`systems/gunplay/upper_body_pose.gd` ajoute un `AnimationNodeBlend2` et un
transitionneur pour les poses de tir/mêlée ; `weapon_visual.gd` anime les
armes/bas du corps (`strike_body_pose.gd`, `primary_hand_pose.gd`,
`support_hand_pose.gd`, `weapon_look_pose.gd`). Le lab d'animation
(`labs/animation_lab/`) qualifie les contacts et expose une grille visuelle ;
il précise que la grille ne prouve pas le contact. Il n'existe pas de Tree
dédié de piochage/bûcheronnage intégré à la locomotion dans `dev`.

Travaux locaux Animation Factory / Human Rig Factory (non suivis, branchés sur
`d41c2e8`/`a8121a8`) :

- Capture RGB MoCap `mining_v01` : 414 images à 30 i/s, 13,767 s, export BVH
  SOMA Native77, retargeté en `mining_pickaxe_v01` (clip de 13,77 s non bouclé)
  sur le mannequin Quaternius ; aucun outil tenu, aucune intégration gameplay.
  `OST-DOC`.
- Essai prise à deux mains P0.3.1 : 43 images (220→262) lues en fondu depuis
  une pose de port (image 40), **sans AnimationTree ni mélange locomotion** ;
  les jambes restent figées en déplacement. Les corrections procédurales
  réécrivent les mains (écart moyen main droite 93,6° vs capture). `OST-DOC`.
- Le lab Human Rig (`lab_actor.gd`, acteur E) démontre un **`AnimationTree` avec
  `AnimationNodeBlendSpace1D` pour la locomotion + `AnimationNodeBlend2` avec
  filtre par os (`filter_path` sur le chemin du squelette)** : la main suit la
  capture à **0,04° près** pendant que la cuisse suit la marche. Sans masque,
  les jambes sont figées. C'est la preuve locale pertinente pour « piochage
  pendant la locomotion sans figer les jambes ». `OST-DOC` (mesure du lab,
  recette visuelle humaine non validée).
- Recommandations locales cohérentes (à valider humainement) : lire le cycle
  complet bouclé plutôt qu'une coupe 220–262 avec fondu depuis une pose
  éloignée ; intégrer via `AnimationTree` + masque haut du corps ; ne pas
  réécrire les mains en production ; combiner la locomotion du bas du corps
  avec une couche additive/override des membres supérieurs et un état
  d'action séparé. `BRIDGE-PROPOSAL` appuyé sur `OST-DOC`.

| Classement | Constats |
| --- | --- |
| Déjà implémenté | `AnimationTree` de base (transition/flux), poses procédurales d'arme/mêlée, animations de clip du mannequin, lab de qualification avec grille et sondes de contacts, rétarget des 30 clips vers 53 os (`human_retarget.gd`). `OST-CODE`. |
| Partiellement implémenté | Blend haut/bas du corps pour le piochage : démontré seulement dans le lab local Human Rig ; clip mining non bouclé, sans outil ni événements de frappe ; pas de synchronisation pieds/impacts intégrée. |
| Amélioration directement applicable | Préférer le masque de squelette `AnimationTree` (filtre par os) au lieu de figer/jouer le corps entier ; conserver un état d'action (piochage) séparé de l'état de locomotion ; exposer les événements de frappe via animation/notify existants. `BRIDGE-PROPOSAL` |
| Expérimentation nécessaire | Mesurer un cycle de frappe complet bouclé sur locomotive marche/sprint/accroupi (erreur de main vs capture, amplitude jambes, continuité vitesse, absence de tremblement) ; foot sliding dans le lab avec grille ; synchronisation impacts/audio. |
| Incompatible avec l'architecture actuelle | Réécrire les rotations de mains/doigts capturées ; adopter le motion matching UE5 comme prérequis ; copier les valeurs de blend de Mirror's Edge (échelle 2009) ou les nœuds UE5. |
| Intéressant à long terme | Motion matching pour la locomotion (quand le volume de clips le justifie) ; état d'animation dérivé du move (comme Mirror's Edge) pour éviter la double machine à états ; événements prédits réseau pour l'animation (Apex) une fois le netcode prêt. |
| Insuffisamment documenté | Aucune REA sur outil+locomotion/masques ; aucune mesure de foot sliding ou de synchro pas dans les jeux ; valeurs de blends des références absentes ou non transférables ; contrat de rythme de frappe (impact frame) local incomplet. |

## Systèmes concernés

- `prototypes/fps-sandbox/player/character_visual.gd`,
  `player/fps_controller.gd` (états/postures), `player/fps_presentation.gd`,
  `player/lab_footsteps.gd`, `player/dodge_roll_pose.gd`, `player/lab_swim_pose.gd`.
- `prototypes/fps-sandbox/systems/gunplay/upper_body_pose.gd`,
  `strike_body_pose.gd`, `weapon_visual.gd`, `weapon_look_pose.gd`,
  `primary_hand_pose.gd`, `support_hand_pose.gd`.
- `prototypes/fps-sandbox/labs/animation_lab/*` ;
  `prototypes/fps-sandbox/tests/animation_transition_test.gd`,
  `character_animation_test.gd` (voir `tests/`).
- Worktree local `feat/animation-mining-v01` (non suivis, sous
  `prototypes/fps-sandbox/`) : `assets/animations/mining_pickaxe_v01/*`,
  `labs/mining_motion_lab/*`, `labs/mining_anim_lab/*`,
  `assets/characters/quaternius/mannequin-mining-v01.glb` ;
  worktree local `exp/human-rig-factory-v02` : `labs/human_rig_lab/*`
  (`lab_actor.gd`, acteur E) ; projet local P03 : `labs/mining_grip_lab/*`.
- Docs : `prototypes/fps-sandbox/labs/animation_lab/README.md`,
  `docs/CHARACTER_PROFILE_P0.md`, `docs/MOBILITY_REFINEMENT.md`.

## À consulter avant intervention

1. `docs/knowledge/workflows/animation-development.md`
2. `docs/knowledge/domains/character-rigging.md`, `locomotion.md`, `BACKLOG.md` (§ KB-05/KB-06)
3. `labs/animation_lab/README.md`, `player/character_visual.gd`,
   `systems/gunplay/upper_body_pose.gd`
4. Docs locales (worktree `exp/human-rig-factory-v02`) :
   `docs/human-rig-factory-v01/README.md`, `02_squelettes.md`,
   `03_rgbmocap_capacites.md`, `04_experiences.md`,
   `05_architecture_et_contrat.md`, `06_procedure_mocap.md`,
   `07_validation_et_recette.md` ; `prototypes/fps-sandbox/labs/mining_motion_lab/README.md`
   (worktree `feat/animation-mining-v01`)
5. REA : `games/mirrors-edge/analysis/05`, `13`, `16` ;
   `games/apex-legends/analysis/09` ; `games/delta-force/analysis/20` ;
   `research/reference-games/o3de/analysis/01-systems.md`,
   `motion-matching/analysis/01-systems.md`.

## Expérimentations recommandées (non obligatoires)

- **EXP-ANIM-01** — Banc « piochage + locomotion » : un acteur avec
  `AnimationTree` (blendspace locomotion + clip mining) et masque sur les os du
  haut du corps ; mesurer main droite/gauche vs capture, cycle des jambes,
  continuité de vitesse et contacts ; tester marche, sprint, arrêt, posture
  accroupie. Critère : pas de réécriture de rotation, jambes libres, erreur
  angulaire main ≤ seuil à fixer par Scott.
- **EXP-ANIM-02** — Bouclage du clip mining : détecter automatiquement une
  fenêtre de cycle entre deux poses de port proches, mesurer la discontinuité
  première/dernière image, produire une version bouclée séparée sans écraser la
  capture source.
- **EXP-ANIM-03** — Événements de frappe : placer l'instant d'impact dans le
  clip/lab et vérifier qu'un seul impact est émis par cycle, sans dépendre de
  la vitesse de lecture (état accéléré/ralenti).
- **EXP-ANIM-04** — Mesurer le foot sliding dans `animation_lab` (grille +
  déplacement profilé) ; ne pas conclure depuis la seule grille statique.
- **EXP-ANIM-05** — Candidats Action Forge / Mesh to Motion (non validés) :
  rédiger d'abord la note de cadrage (périmètre, entrées/sorties, licences,
  formats Godot/Blender) ; puis, seulement après validation humaine, traiter un
  même clip de référence dans un lab isolé et comparer au pipeline RGB
  MoCap/retarget bind-space actuel (erreur angulaire, contacts, continuité,
  artefacts, temps de production, CPU/GPU) avec recette visuelle humaine et
  décision go/no-go. Aucune intégration avant validation.
