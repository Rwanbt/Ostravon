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
| GDScript A3 | 22 captures, tests géométriques, porte mobile directe, 14/15 screening charge | Dégradation du champ indirect, pas de HRTF physique, T60 non démontré |
| Nexus / Steam Audio | Source Linux reconstruite, correctif scène vide et API lecture validé ; signal natif binaural, 4 replays communs | Porte ouverte/fermée identique, pathing désactivé, décroissance tardive non prouvée, charge, licences et Windows non qualifiés |
| OMG Audio | Source Linux reconstruite, captures HRTF/occlusion statique réelles ; 9 cas comparables | 5/5 screenings CPU invalides, gain/limiteur différents, limite 24 voix, objet non libéré, Windows/GPU non validés |

Les mesures OMG ne permettent pas de conclure à l'impossibilité d'une
configuration GPU ou CPU moins coûteuse. Nexus n'est pas déclaré vainqueur
sur la seule base du correctif ou de la sortie binaurale. Voir
[runbook et résultats](../runbooks/acoustic-benchmark.md).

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
runtime non engagée. A3.13 : mapping tirs/pas/autres et cohérence de propagation
à implémenter après qualification ; A3.14 : délai sur trajet distant, directivité,
HRTF et listener tête, sans retard artificiel de la commande locale. Les délais
théoriques ne sont pas encore des délais mesurés dans le moteur. A4 air/eau,
A5 multijoueur, A6 suppression du prototype restent bloqués par les critères
ci-dessus. Aucun merge ni déploiement demandé.
