# ADR-0009 — Fondation humaine modulaire et chantiers parallèles

- Statut : retenu pour le prototype à la demande du mainteneur (11 décembre 2026). Ni choix définitif de moteur, ni validation d'un moteur de cheveux, ni remplacement du mannequin FPS.
- WorkItems : #63 (socle commun), #64 (animation), #65 (coiffage).

## Contexte / alternatives

Le Character Lab V7 mélange identité, aperçu, rig, retargeting et géométrie capillaire. Le backend recrée des cartes à partir de positions analytiques et retouches, sans conservation de longueur ni solveur dynamique. Le rendre plus complexe dans la même classe ferait partager à deux sessions les mêmes fichiers et les mêmes risques. Une réécriture complète simultanée ferait perdre le référentiel morphologique éprouvé et les tests existants. Un moteur GPU unique imposé immédiatement limiterait l'expérimentation et les plateformes. Retenir la composition, des contrats minces effectivement consommés, des laboratoires séparés et la comparaison de backends. Garder V7 en référence, pas comme nouveau standard de qualité.

## Décision : frontières concrètes

| Périmètre | Autorité / contenu | Écritures parallèles |
|---|---|---|
| `systems/character/anatomy/` | Catalogue canonique de 155 paramètres, 294 cibles | Gelé jusqu'à PR commune |
| `assets/characters/human/human_foundation*`, `rig_fit.json` | Maillage HM08, UV, 5 maillages skinnés, 53 os, manifestes, repères | Gelés ; nouvelle version et migration si changement |
| `systems/character/surface/` | Matériau de peau/yeux, détails indépendants | Gelé sauf `groom_overlay.gdshaderinc` réservé #65 |
| `systems/character/human_dna.gd`, `human_appearance.gd`, `human_pose_frame.gd` | Enveloppe identité, composition, contrat de pose | Gelés ; changements additifs coordonnés en PR de contrat |
| `systems/character/animation/`, `labs/animation_lab/` | Ajustement du rig, poses, retarget, IK, expressions, tests visuels | #64 |
| `systems/character/groom/`, `assets/characters/human/hair/` | Données, générateurs, courbes, solveurs, rendu, masques de pilosité | #65 |
| `labs/groom_studio/` | Nouvel éditeur, à créer dans #65 | #65 |
| `labs/character_lab/` | Laboratoire V7/V8 de référence et tests historiques | #65 pour transition; #64 n'y touche pas |
| `labs/shared/human_preview_stage.gd` | Construction viewport, caméra et éclairage communs | Gelé ; extensions via compositions locales |
| `tests/human_adaptive_rig_test.gd`, futurs `human_animation_*_test.gd` | Tests animation indépendants | #64 |
| `tests/human_groom*_test.gd`, futurs `human_groom_*_test.gd` | Tests grooming | #65 |
| `tests/human_foundation_test.gd`, `human_module_contract_test.gd` | Régressions du socle et intégration (ne pas affaiblir) | PR commune / intégrateur |
| `tools/human/animation/`, `assets/characters/human/animations/` | Nouveaux outils et données animation | #64 |
| `tools/human/groom/`, outils existants hair/groom | Nouveaux outils et données grooming | #65 |
| `tests/scenarios.txt`, export presets, CI, jeu FPS, réseau | Registres partagés / gameplay | Intégrateur seulement; hors périmètre des deux lots |

Le code du prototype reste en GDScript typé. Ne pas multiplier les abstractions spéculatives : le seul port de moteur ajouté ici est réellement utilisé par le backend V7 et par un backend enregistreur de test. L'éditeur ne doit jamais importer un solveur natif directement. Le rendu peut changer sans changer l'identité ni l'animation.

## Contrats de fonctionnement

- `HumanDNA` v8 sérialise la morphologie, peau, visage et la clé `hair` déléguée à `GroomDocument`. Ce document a son propre `schema_version` (1) et `format` (`legacy_v7`), et encapsule `data`. DNA v1–v7 migrent sans réécrire les anciennes sauvegardes. Une prochaine représentation de courbes ajoute son format/version dans `groom/data/`, sans modifier le schéma extérieur. Le champ `dna.hair` est un accès de compatibilité au style historique, pas l'API du futur solveur. Pas de dépendance envers un plugin binaire, ni de type GPU dans les données sauvegardées.
- `HumanAppearance.new()` crée un humain sans pilosité ni géométrie de coiffage. `HumanAppearance.new(backend)` injecte un `GroomBackend`, par instance, avant `bind_model(model)`. Les trois opérations du port : `bind(body, surface)` une fois sur une instance neuve; `apply(document, morphs)` uniquement lors d'un changement d'identité/coiffure; `publish_pose(frame)` à la fin de la pose animée. Le backend possède ses nœuds, son cache et ses ressources. Il ne modifie ni morphs, ni rest skeleton, ni document en lecture; la surface ne lui appartient pas hors des paramètres d'overlay. Les matériaux et inverse binds restent isolés par instance. `apply_anatomy` refit sans invoquer le backend; si un humain avec cheveux change de morphologie, l'orchestrateur applique ensuite le groom puis republie la pose finale. Pas de refit de morphologie chaque frame.
- `HumanPoseFrame` contient les dictionnaires `rest` et `pose` par nom d'os, tous deux en espace local du MeshInstance3D HumanBody (mètres, Y haut, +Z devant), `body_world_transform` pour l'inertie, `delta_seconds` (0 lors d'une resynchronisation/pose statique; >0 pour le temps simulé), `skin_transform(name) = pose * inverse(rest)`. Snapshot frais à chaque publication, sans référence de nœud. Lecture seule par convention, pas de garantie de thread safety; copier les buffers si transfert vers un thread/GPU. Les noms existants (`head`, etc.) sont stables. Un consommateur qui exige un os doit valider sa présence; le helper retourne identité si absent. La pose est produite après retarget, IK et modifiers; pour un moteur asynchrone, ne consommer qu'un snapshot final validé et gérer la latence explicitement. Les colliders du groom se construisent depuis les repères et la morphologie, sans écrire dans le rig.
- Les assets canoniques et leur SHA sont un contrat (source, topologie, index de racines, ordre des morphs, os). Le rig adaptatif actuel reste limité au canon 53 os. Un ajout d'os, changement de rest, UV ou topologie nécessite un lot de migration et une revue commune avant adoption. Les expressions peuvent d'abord être expérimentées hors du GLB partagé. Les coiffures historiques ancrées à des indices doivent conserver leur table ou migrer explicitement; jamais réinterpréter silencieusement les index.
- Le viewport partagé construit une instance neuve par lab. La caméra orbitale n'écrit pas dans le personnage. Le Character Lab ancien reste un étalon; Animation Lab n'importe ni `groom/legacy`, ni ses contrôles. Le futur Groom Studio utilisera le même port et ses propres commandes/undo; aucun contrôle d'animation n'est requis pour fonctionner.

## Ordre de mise à jour et isolation

1. Charger/valider DNA, appliquer les morphs et recalculer rest et inverse binds ensemble. 2. Construire/mettre à jour les racines et guides dans cet espace de repos. 3. Échantillonner le mouvement, résoudre IK, appliquer expressions et modifiers. 4. Capturer la pose finale et publier le snapshot. 5. Mettre à jour la simulation de groom et le rendu, sans remonter vers l'animation. Si une morphologie change, invalider seulement les données concernées et reconstruire à la frontière de révision, puis rééchantillonner la pose. La simulation ne doit pas devenir une source de hitboxes ou d'état réseau autoritaire.

## Développement parallèle et fusion

Après fusion de #63 sur `dev`, créer des worktrees distincts depuis le même `origin/dev`. Ne pas partager le checkout, le cache Godot, les scènes ouvertes ni les sauvegardes `user://` des tests. `git fetch origin dev` avant rebase; jamais force-push des branches d'autrui. Chaque PR indique son WorkItem, le hash de base, ses chemins et les tests. Les nouveaux tests sont ajoutés au registre par l'intégrateur en fin de branche; ne pas déplacer ni supprimer les entrées des autres. Une modification de contrat partagé est d'abord livrée dans une petite PR dédiée, puis les deux branches se resynchronisent; pas de modifications divergentes au même contrat. Revue des diffs et CI verte avant fusion. Les prototypes humains restent hors des exports client et serveur existants (91 Mo d'assets non qualifiés) et hors contrôleur FPS. L'intégration en jeu est un futur ticket, après qualification des deux branches.

## Portes de qualité

- Import propre et tests historiques inchangés en substance; V8 migration réelle, backend de test injecté, identité sans backend, pose locale avec placement mondial non trivial, absence de reconstruction de géométrie sur pose seule, isolation de deux instances et caméra indépendante.
- Animation : rig proportionné, tests d'offsets/contacts et de retarget, phase/lecture, IK et sockets sous morphs extrêmes; la validation numérique n'est pas une validation artistique.
- Groom : suivre `prototypes/fps-sandbox/docs/GROOM_STUDIO.md`; aucune dépendance GPU tierce ne devient obligatoire avant qualification de licence, plateforme, édition dynamique et performance. Pas d'adoption par simple comparaison de captures.
- Revenir en arrière : le backend V7 reste disponible dans son laboratoire, et l'animation sans backend reste le chemin minimal. Pas de changement de gameplay ni de réglage utilisateur existant. Les exports source du personnage ne sont pas inclus dans les builds publics de jeu de ce checkpoint.
