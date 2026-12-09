# A3.13–A3.14 — Contrat expérimental des événements et de l'écoute

Statut : **référence hors ligne, non connectée au jeu**. Aucun moteur natif n'est
retenu. Ce document décrit les points d'intégration observés dans la branche
expérimentale au 9 décembre 2026 ; il ne valide ni une HRTF à l'écoute, ni la
synchronisation des horloges réseau, ni un délai de propagation effectivement rendu.

## Points d'entrée du prototype préservé

| Famille | Origine et lecture actuelle | Bus existant | Invariant à préserver |
|---|---|---|---|
| Tir | `WeaponVisual._on_fire` → `GunplayFeedback.shot` → `_play_reflective_shot` | `Gunshots` | Tir local réactif ; même échantillon et variation pour direct/indirect ; origine observateur selon le résultat confirmé |
| Impacts | `GunplayFeedback.impact` → `ImpactSlot.audio` | `BodyHits`, `TargetHits`, `WorldImpacts` | Résultat/normal/surface conservés ; aucune décision de dégâts acoustique |
| Rechargement | `GunplayFeedback.reload_cue` | `Reloads` | Maintenir annulation, durée et gain du feedback |
| Manipulation/corps à corps | `GunplayFeedback.handling_cue`, `melee` | `Handling`, `Melee` | Ne pas transformer une frappe en coup de feu |
| Pas locaux | `LabFootsteps._on_foot_contact`, événement `CharacterVisual.foot_contact` | `Footsteps` | Un son par contact validé, pas par distance parcourue ; surface, posture et variation préservées |

`GunplayFeedback.attach_observed_source` possède déjà des voix spatiales pour
les sons des autres personnages. Les effets de tir/collision sont des
présentations de résultats de jeu, non des commandes réseau supplémentaires.
Le code actuellement lu ne démontre pas une diffusion distante des événements
`LabFootsteps` ; celle-ci est **à inventorier avant intégration**.

`LabSpatialAudio.PROFILES` définit actuellement huit bus, les atténuations et
distances artistiques. `LabAudioMix.BASE_DB`, `EVENT_HEADROOM_DB`, les trims et
`RecordedAudio` sont une autre responsabilité : aucun coefficient physique ne
doit écraser ou appliquer deux fois ces gains. `LabOcclusionVoice` utilise
actuellement la position de la caméra courante comme auditeur ; un moteur HRTF
définitif devra utiliser une ancre **tête de l'avatar local** et son orientation,
indépendamment du déplacement d'une caméra spectateur.

## Contrat expérimental v1

`tools/acoustics/event_reference.py` fournit et valide un événement sérialisable
avec `event_id`, `source_id`, `bus`, `locality`, `stream_key`, `source_position_m`,
`source_forward` et `physical_tick`. Le vecteur avant est unitaire et les positions
sont exprimées en mètres. `locality` distingue `local_feedback` et
`remote_world`. L'UI et la musique ne sont **pas** des catégories acoustiques de
ce contrat et doivent rester hors du backend spatial.

La référence de vol utilise `physical_reference.speed_of_sound` ; le chemin
éventuel ne peut être plus court que la distance euclidienne. Le calcul fournit
une **durée théorique**, jamais un `sleep`, une file réseau ou un retard ajouté
à une commande locale. Pour `local_feedback`, le délai de lecture supplémentaire
est explicitement **zéro**. Pour `remote_world`, il reste `null` : le calendrier
de restitution nécessitera une horloge de simulation synchronisée, un traitement
des paquets tardifs, un budget de jitter, ainsi qu'une politique d'annulation et
de vieillissement de la source. Ajouter mécaniquement la durée théorique au
temps de réception d'un paquet créerait une seconde latence non maîtrisée.

`reference_cardioid_pressure` calcule un diagramme mathématique simple entre
direction de la source et tête de l'auditeur. Il n'est **pas** une directivité
mesurée ou un réglage adopté pour les armes. Ne pas l'utiliser comme coefficient
de mixage en jeu avant étalonnage et comparaison sur sorties PCM réelles.
`reference_head_angles` fournit un azimut signé (+ vers la droite) et une
élévation à partir de l'orientation **tête** (`forward`, `up`) ; une source
confondue avec la tête rend la direction invalide au lieu d'inventer un angle.
À la verticale exacte, l'azimut est indéfini et reste `null`.
Les angles ne sélectionnent ni ne prouvent une HRTF particulière.

## Vérification et critères non encore remplis

Les tests `test_event_reference.py` vérifient le zéro délai additionnel local,
le vol théorique distant, l'impossibilité d'un chemin plus court que le direct,
les azimuts/élévations dans le repère de la tête, la directivité de référence
et le rejet d'entrées invalides.

L'intégration ultérieure devra démontrer : même source audio entre direct et
indirect, annulation lors du changement de vie/scène, pas de double HRTF ou
atténuation, aucun traitement sur le serveur, maintien de la parité ENet,
absence de latence de commande locale, position/orientation de tête en
1re/3e personne et transitions de sources en mouvement. Aucun de ces tests
runtime n'est prétendu réussi par les seules fonctions hors ligne.

## Extension requise — voix continue

Les chats de proximité et entre amis sont des exigences distinctes. Le contrat
d’événement v1 reste inchangé : la voix continue nécessite un contrat de flux
et deux bus séparés, sans propagation environnementale pour le canal privé.
Voir [RFC canaux vocaux](../rfcs/voice-channels.md) pour le routage, la sécurité
et les essais de coexistence à ajouter avant A5. Aucun runtime vocal intégré.
