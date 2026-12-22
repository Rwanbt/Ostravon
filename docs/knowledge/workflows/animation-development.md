# Workflow — développement animation

Pour toute mission animation, piochage/hache, transition, masque, couche,
événement d'impact, synchronisation de pas ou intégration d'un clip MoCap.

## 1. Cadrer

- Lire `domains/animation.md`, `domains/character-rigging.md`,
  `domains/locomotion.md` et `APPLICATION_MAP.md` § Animation.
- Identifier le livrable : nouveau clip ? intégration masque/couche ? événement
  de frappe ? correction de transition ? validation visuelle ? Ne pas élargir
  vers le gameplay, la récolte, le réseau ou les assets hors périmètre.
- Travaux locaux concernés : branche `feat/animation-mining-v01` (`d41c2e8`,
  assets/scripts non suivis), branche `exp/human-rig-factory-v02` (`a8121a8`,
  docs/labs non suivis), projet P03 (`labs/mining_grip_lab` hors dépôt). Ne pas
  écrire dans ces worktrees sans mandat ; utiliser un nouveau worktree/branche
  isolés depuis `dev`.

## 2. Vérifier les sources

- `REA-Game:games/mirrors-edge/analysis/05-animation-and-first-person-body.md`,
  `13`, `15`, `16` : état anim dérivé du move, nodes, contrôles procéduraux
  (springs, IK, foot placement), notifies de contact/surface.
- `REA-Game:games/apex-legends/analysis/09-animation-and-predicted-events.md` :
  activités, couches/overlays, événements prédits.
- `REA-Game:games/delta-force/analysis/20-animation-system.md` : PoseSearch
  (noms), snapshot poses, IK mains séparée 1P/3P, LOD/URO.
- Références : `o3de` (priorités/transitions), `motion-matching` (features,
  coût de transition), `ozz-animation` (échantillonnage).
- Docs locales : Human Rig Factory `README.md`, `04_experiences.md`,
  `05_architecture_et_contrat.md`, `06_procedure_mocap.md`,
  `07_validation_et_recette.md` ; `mining_motion_lab/README.md`.
- Qualification d'outils 2026 :
  `REA-Game:research/tooling/ai-production-tools-2026/analysis/03-animation-and-rigging.md`
  (diagnostic par couches : clip source, retarget/bake, AnimationTree/masques,
  attache gameplay ; Cascadeur/UniRig/anymove non adoptés) et
  `REA-Game:research/tooling/agent-quality-loops-2026/` (boucles de qualité,
  sans adoption). Aucun outil supplémentaire installé.
- Rappel : aucune REA ne fournit de recette « outil + locomotion » ou de
  masques chiffrés ; les mesures locales sont des `OST-DOC`, pas des faits REA.

## 3. Examiner l'existant

- `player/character_visual.gd` : `AnimationTree`, `AnimationNodeTransition`,
  time scale/seek, clips de locomotion/personnage.
- `systems/gunplay/upper_body_pose.gd` : `AnimationNodeBlend2` + transitionneur
  pour les poses de bras/arme ; `weapon_visual.gd` et poses procédurales.
- `labs/animation_lab/*` : qualification des contacts et grille visuelle (ne
  prouve pas le contact).
- Clip `mining_pickaxe_v01` : 414 images/30 i/s, 13,77 s, non bouclé, sur
  Quaternius 65 os ; export BVH SOMA Native77 source dans le worktree local.
- Rechercher les tests existants (`tests/animation_*`, `character_animation_test.gd`,
  `weapon_*`, lab `verify_lab.gd`) et les exécuter avant de modifier.

## 4. Concevoir l'intégration sans figer les jambes

- **Séparer locomotion et action** : la locomotion reste pilotée par le
  contrôleur/état de mouvement ; l'action (piochage) est une couche ou un état
  d'action dédié.
- **`AnimationTree` avec masque de squelette** : combiner un blendspace de
  locomotion bas du corps et le clip d'action en filtrant par os (`filter_path`
  sur le chemin du squelette) pour que le haut du corps suive l'action et les
  jambes la locomotion. C'est le mécanisme mesuré dans le lab Human Rig
  (acteur E) : main = capture à 0,04° près, cuisse = marche ; sans masque les
  jambes restent figées.
- **Clip** : jouer un cycle complet bouclé plutôt qu'une coupe 220–262 avec
  fondu depuis une pose lointaine ; ne pas écraser la capture source : produire
  un nouveau GLB/clip avec soudure première/dernière image vérifiée.
- **Prise d'outil** : repères de main/socket + IK de soutien pondérée ; ne pas
  réécrire les rotations de mains/doigts capturées en production (écart mesuré
  93,6° moyen main droite dans P0.3.1).
- **Événements** : un impact par cycle de frappe via événement d'animation ou
  signal existant (`strike_contact`), découplé de la vitesse de lecture ;
  vérifier qu'un clic unique produit un seul événement.
- **Transitions** : définir les états (idle→swing, swing→swing combos,
  swing→sprint/stop, équipement/déséquipement), temps de fondu bornés et
  interruption ; tester les transitions à delta variable.
- Ne pas copier de clips, squelettes ou noms d'assets de jeux étudiés.

## 5. Tester

- Vérifier l'import Godot (nombre de clips, durée, pas d'erreur d'import),
  l'erreur angulaire main/doigts vs capture, la continuité boucle (pose et
  vitesse), le suivi des jambes par rapport à la locomotion, les contacts
  pieds/semelle et l'absence de traversée d'outil.
- Exécuter les tests headless ciblés et les régressions animation/équipement ;
  si Godot est disponible, produire captures/vidéo et recette humaine.
- Mesurer l'impact sur les performances d'animation avant/après si le nombre
  de pistes, modificateurs ou filtres augmente significativement.

## 5 bis. Candidats futurs Action Forge et Mesh to Motion (non validés)

Avant toute expérimentation ou mention comme solution :

- rappeler explicitement qu'**aucune spécification, licence, mesure ni
  implémentation** de ces outils n'est établie dans le dépôt ou REA-Game à la
  date ; ne pas les considérer comme validés ;
- rédiger une note de cadrage (question, périmètre, entrées/sorties, formats
  Godot/Blender, squelettes cibles, licences, provenance des données) ;
- définir un protocole isolé comparant la sortie au pipeline actuel
  (RGB MoCap/GEM-X → BVH SOMA → retarget bind-space → GLB → `AnimationTree` +
  masque) sur un clip de référence : erreur angulaire, contacts, continuité,
  artefacts, temps de production, coût CPU/GPU ;
- exiger recette visuelle humaine et décision humaine go/no-go avant toute
  intégration ; aucun asset, clip ou fichier existant n'est modifié par
  l'essai.

## 6. Documenter et clôturer

- Documenter clip source, transformations (retarget, orientation, échelle,
  bouclage), commandes, limites et état de validation humaine.
- Mettre à jour `domains/animation.md` si un fait Ostravon validé est nouveau.
- Aucun commit/push/merge sans validation de Scott ; laisser les autres
  worktrees et animations existantes intacts.
