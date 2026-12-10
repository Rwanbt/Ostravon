# ADR-0007 — Qualification des moteurs acoustiques natifs

Statut : proposé, décision intermédiaire expérimentale ; aucun moteur retenu
pour la production. 2026-12-09. Issues #47–#50.

## Contexte et décision intermédiaire

Conserver A1–A3.7 sur la PR #46 comme référence figée
(`c743128a010029243b0b4a6fbf7305e95455a955`). La branche
`experiment/acoustic-benchmark` ne modifie pas les systèmes de jeu ni les
réglages artistiques historiques. Les extensions restent dans des projets
jetables isolés, et seuls scripts, correctif source, données de référence et
preuves synthétiques sont versionnés. Pas de binaires tiers dans le dépôt.

Le contrat de comparaison est un export versionné de géométrie (transform,
dimensions, matériau, état dynamique), positions source/auditeur, orientation,
impulsion PCM16 identique, fréquence et fenêtre, réponse réelle stéréo et
métadonnées d'intégrité. Un pilote externe est interchangeable au niveau du
laboratoire, pas encore au niveau du runtime de jeu. Aucun calcul audio côté
serveur, aucun changement des événements réseau, aucun délai artificiel local.

## Alternatives évaluées

| Solution | Preuve | Limite actuelle |
|---|---|---|
| GDScript A3 | 22/22 captures historiques réanalysées et intégrité validée ; 18 diagnostics binauraux exploitables ; porte mobile directe ; 14/15 screening charge | Dégradation du champ indirect, absence de HRTF physique, aucun EDT/T20/T30/T60 large bande valide |
| Nexus / Steam Audio | Correctif scène vide, sortie binaurale ; réparation du routage wet ; queue humide réelle dans pièce fermée et porte ouverte ~6,49× l'énergie de la porte fermée, également sous Embree | RT60 non prouvé, pathing désactivé, 5/5 charges à 8–128 invalides avec 128 rayons, licences et Windows non qualifiés |
| OMG Audio | Captures HRTF/occlusion réelles ; 9 cas comparables ; mode GPU disponible et sortie réelle après initialisation ; nettoyage de fin de sonde testé | 5/5 CPU haute qualité, 5/5 CPU allégés et GPU 8 sources invalides en temps réel ; biais HRTF frontal, panic EGL GPU et Windows non qualifiés |

Les mesures OMG ne permettent pas de conclure à l'impossibilité de toutes les
configurations GPU/CPU sur d'autres machines ou après optimisation. Nexus ne
peut être retenu à ce stade : ses premières charges réelles échouent aussi,
malgré des progrès mesurables sur les réflexions. Voir
[runbook et résultats](../runbooks/acoustic-benchmark.md).

## Preuves supplémentaires du 9 décembre — décision toujours ouverte

- Nouveau calcul non destructif des **22 PCM A3** avec la version finale de
  l'analyseur : 22 signaux/captures valides, 18 diagnostics binauraux valides,
  zéro estimation large bande EDT, T20, T30 ou T60 valide. Conservation des
  données brutes et des résultats invalides, sans assouplissement de seuil.
- **Nexus :** le bus de réverbération était placé avant le bus `Effects` dans
  l'ordre de mixage Godot, donc sans envoi effectif vers `Effects`. Le banc
  crée désormais `ResonanceWet` **après** `Effects` et capture séparément wet
  et mix final. Dans la pièce fermée : énergie totale ~0,005132, dont
  ~0,001137 wet, activité wet jusqu'à ~2,26 s ; seul l'EDT de la sortie
  wet isolée a été estimé à 0,473 s (R² 0,992, 9 points). Aucun T20/T30/T60
  fiable. Portes : sortie ouverte/fermée ~6,49× d'énergie, via réflexions ;
  le direct reste obstrué dans les deux positions, ce qui ne constitue **pas**
  une preuve de pathing ou de diffraction physique.
- **Nexus sous charge :** entrepôt, 1 s de chauffe/3 s mesure, 8/16/32/64/128
  sources, rayons 128 : dérives respectives -0,585/-0,956/-1,246/-1,815/
  -2,315 s, tous invalides au seuil commun ±0,4 s ; le cas 128 présente
  également une anomalie de comptage. Le benchmark fournit des compteurs
  natifs, non une mesure CPU/DSP indépendante par thread.
- **OMG CPU allégé :** qualité 0, budget de rendu 0, 128 rayons, 2 rebonds,
  16 rayons tardifs ; cinq charges invalides avec dérives -0,864/-1,096/
  -1,061/-1,514/-1,444 s. Ne pas comparer leur qualité comme identique à
  la configuration CPU haute.
- **OMG GPU :** mode GPU signalé actif par le backend après attente, PCM stéréo
  réellement capturé à 8 sources, mais -0,817 s de dérive (invalide).
  L'identité de l'adaptateur GPU, la VRAM et le panic EGL à l'arrêt restent à
  qualifier. Biais frontal HRTF +5,27 dB reproduit, cause non établie.
- Les sorties natives ont été mesurées sous Linux avec `Dummy` pour la
  capture numérique : cela **n'établit pas** la latence matérielle, la qualité
  perceptive au casque, la compatibilité Windows ou la stabilité de production.

Le contrat A3.13–A3.14 présenté dans
[la référence des événements](../runbooks/acoustic-event-reference.md) est
entièrement hors ligne : entrées/repère tête/temps de vol et cas local sans
retard supplémentaire, **sans branchement à un backend en jeu**.

## Conditions de sélection finale

- Rejouer les mêmes fixtures avec chaque moteur ; prouver séparément direct,
  occlusion/transmission, réflexion, diffraction, absorption, décroissance,
  rotation et portes mobiles ; capture valide et test perceptif à gain égal.
- Tester 8/16/32/64/128 émetteurs sur Linux et Windows, y compris sources
  simultanées, mouvement, transitions et 3 répétitions de 30 s après chauffe.
  Séparer temps principal/physique, simulation asynchrone, DSP, mémoire,
  dérive, voix virtuelles et dégradations ; latence matérielle avec loopback.
- Construire depuis versions verrouillées sur les deux cibles, inventorier
  licences/NOTICE/HRIR et obligations de redistribution. L'addon Nexus est
  MIT et Steam Audio Apache-2.0 ; OMG Apache-2.0 avec composants MPL-2.0 au
  niveau fichier. L'audit final du graphe lié par cible reste nécessaire.
- Une fois le moteur sélectionné, définir le contrat runtime injectable
  (source, transform, catégorie, matériau, événement, état géométrie et
  listener tête avatar), tests d'annulation et d'arrêt, budget local et
  politique de dégradation, sans double panning/atténuation ni double mix.
  Réutiliser les banques et préserver les bus UI/musique et trims utilisateur.

## Suite et non-objectifs

A3.12 : références physiques et calculs de diagnostic préparés, calibration
runtime non engagée. A3.13 : inventaire des familles d'événements et contrat
hors ligne de propagation ; A3.14 : temps de vol, directivité de référence et
angles de tête vérifiés mathématiquement, mais **aucune HRTF ou horloge distante
branchée au gameplay**. Les délais théoriques ne sont pas encore des délais
mesurés dans le moteur. Aucun retard artificiel sur le local. A4 air/eau,
A5 multijoueur, A6 suppression du prototype restent bloqués par les critères
ci-dessus. Aucun merge ni déploiement demandé.

## Extension de périmètre à qualifier

La [RFC canaux vocaux](../rfcs/voice-channels.md) décrit les deux modes
confirmés : proximité spatialisée et amis privés non spatialisés. Ajouter
les charges de voix continue aux mesures de sélection, sans remplacer la
matrice existante ni anticiper le choix du moteur ou du transport.
