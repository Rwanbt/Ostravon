# Comparaison des moteurs acoustiques — A3.8 à A3.12

## Objet et référence

Suite au retour d'Erwan (réalisme physique prioritaire), la PR #46 reste le prototype
historique A1–A3.7, `c743128a010029243b0b4a6fbf7305e95455a955`. Le laboratoire
comparatif est développé séparément dans `experiment/acoustic-benchmark` (issue #47).
Ni les coefficients de présentation du moteur existant ni le mix de jeu ne changent.
Aucun backend natif n'est accepté en production à ce stade.

## Scènes communes

Unité : 1 mètre ; auditeur `(0, 1.4, 0)`, orientation avant -Z / haut +Y sauf cas
explicitement indiqué. Les indices historiques 0–8 sont inchangés. Les fixtures
(boxes) sont exportées avec centre, dimensions, colonnes de base et matériau ;
les collisions désactivées sont distinguées. Le sol de référence visuel du champ
libre n'est pas une surface acoustique. Ne pas l'importer dans un autre backend.

| Indice | Cas | Mesure principale |
|---:|---|---|
| 0–8 | Recette A3.7 | Distance, côtés, façade, angle, porte, pièce, entrepôt, tunnel, absorbant |
| 9 | Pièce fermée tournée de 37° | Invariance par rotation de la scène, source tournée aussi |
| 10 | Couloir en L | Trajet direct bloqué, passage en deux segments |
| 11 | Porte 35 cm | Ouverte / fermée / rouverte, diffraction et transition |
| 12 | Source à (0, 8, -6) m de l'auditeur | Élévation à distance constante 10 m |
| 13 | Source à (0, -8, -6) m | Contrebas (repère potentiellement masqué par le sol visuel) |
| 14 | Source à (0, 0, 10) m | Avant/arrière à distance constante |

Pour le cas 9, comparer les signaux après rotation conjointe de l'orientation de
l'auditeur si l'on veut tester l'invariance binaurale. À orientation d'écoute
fixe, la distribution stéréo peut légitimement varier.

## Acquisition et analyse

Linux (depuis la racine du dépôt) :

```sh
out="$PWD/build/acoustic-benchmark/room"
mkdir -p "$out"
XDG_DATA_HOME="$(mktemp -d)" godot --headless --audio-driver Dummy \
  --path prototypes/fps-sandbox --script res://tests/acoustic_impulse_probe.gd -- \
  --out="$out" --scene=5 --door=closed --mode=4 --seconds=12
python3 prototypes/fps-sandbox/tools/acoustics/acoustic_metrics.py "$out"
python3 -m unittest discover -s prototypes/fps-sandbox/tools/acoustics -v
```

Windows : créer un répertoire vide et isoler `$env:APPDATA`/`$env:LOCALAPPDATA`
au niveau du processus de test ; passer le même chemin absolu à `--out`,
les mêmes arguments à Godot 4.7.2 et utiliser `py -3` pour les outils Python.
Commande Windows non exécutée ici ; vérifier l'isolation effective de `user://`
avant l'écoute et la capture. Utiliser un processus neuf par cas.

Formats du contrat d'acquisition v1 : `metadata.json`, `stimulus.s16le` (PCM16
mono, impulsion 4096 à 50 ms, durée 120 ms au taux de mixage), `baseline.f32le`
(1 s sans source) et `response.f32le` (deux float32 little-endian entrelacés
G/D, capture demandée 12 s). Le probe local capture `Effects` avant limiteur,
le mode complet A3.7 et le mix par défaut, sans toucher aux préférences du joueur.
Les modes 0 à 7 sont ceux d'A3.7. Le répertoire doit être vide ; les captures
ne doivent pas écraser une campagne antérieure. Le taux réellement obtenu et le
nombre de trames font foi, pas la durée demandée. Utiliser `Dummy` uniquement
pour la mesure numérique, l'écoute sur le vrai périphérique restant distincte.

Analyse Python sans dépendance : énergie par oreille, crête, bruit de fond,
fraction d'énergie dans les 50 premières ms suivant le début détecté, courbe de
Schroeder large bande (intégration inverse, pas de compensation du bruit), EDT,
T20 et T30 *extrapolés* seulement si l'intervalle est résolu (bins de 10 ms,
8 points min, R² >= .95, marge de bruit/queue >= 15 dB). Le début détecté est
relatif à la fenêtre et n'est pas une mesure de temps de vol absolu. Le signal
direct et les premières réflexions ne sont pas séparés par la métrique 50 ms.
Le niveau est numérique et ne constitue pas un SPL calibré. Ce n'est pas une
mesure ISO 3382. Les bandes d'octave 125–8000 Hz utilisent des filtres
Butterworth de diagnostic, non certifiés IEC. Le plancher de décroissance
du filtre est contrôlé par une impulsion sèche. T60 exige un intervalle
mesuré de -5 à -65 dB et un ajustement valide. Le déclenchement synchronisé
au périphérique reste à réaliser. Une valeur invalide est un résultat
explicite, jamais remplacé par le proxy géométrique de A3.5.

## Campagne de charge à reproduire sur chaque backend

- Deux postes Linux et Windows, même révision des fixtures, même échantillon,
  mêmes gains d'entrée et taux de mixage ; conserver les paramètres exacts du
  backend, SHA des dépendances, CPU, GPU, OS, fréquence et taille des blocs.
- 8, 16, 32, 64, 128 émetteurs distincts : répartir uniformément sur un cercle
  de rayon 10 m, alternance de hauteurs 1,4/3 m, positions et identifiants
  déterministes. Deux workloads : sources continues (signal mono bouclé, gain
  faible constant pour ne pas saturer) et transitoires (une impulsion chaque
  seconde par source, déphasée uniformément). Répéter en pièce et en champ libre,
  avec auditeur mobile et porte ouverte/fermée. Fixer la graine et le trajet
  dans le futur runner commun ; ne pas assimiler cette prescription à un test
  déjà exécuté. 10 s de chauffe, 30 s de mesure, 3 répétitions minimum.
- Mesurer séparément le coût thread principal/physique (P50/P95/P99/max),
  simulation asynchrone, occupation DSP (temps/bloc et échéance), dropouts,
  voix demandées/actives/virtualisées, RSS/VRAM, temps de démarrage et mémoire
  des probes. Si non exposé, marquer indisponible plutôt que déduire du FPS.
- Mesurer également la continuité d'un déplacement et d'une porte, invalidation
  de géométrie, rendu sur casque, routage des catégories, aucun traitement de
  l'interface/musique, aucun calcul acoustique côté serveur. Les choix de seuils
  de qualité et de budgets cibles seront arbitrés à partir des mesures A3.11.

## Historique du premier checkpoint (Linux, Ryzen 7 2700, Godot 4.7.2)

| Cas | Trames | Énergie avant 50 ms | Estimation T20/T30 |
|---|---:|---:|---|
| Champ libre, direct | 86 016 | 100 % | Invalide : réponse directe |
| Béton fermé, complet | 528 384 | 97,340 % | Invalide : intervalle non résolu |
| Béton fermé tourné, complet | 528 384 | 97,760 % | Invalide : intervalle non résolu |

44 100 Hz, aucune trame perdue, fond/queue finale nuls dans ces captures ;
fenêtres réelles 1,9505 s / 11,9815 s. 22 assertions géométriques, 6 tests
Python (dont décroissance synthétique 1,2 s et rejet du bruit/troncature),
28/28 ancien test de laboratoire, campagne locale complète 43 suites / 1 289
assertions. Journaux et captures non versionnés sous `build/audio-a38/`.
Import frais avec `--import --quit` : segfault initial lors d'import OGG ;
relance avec la commande du runner `--editor --import` réussie. Ne pas
confondre le succès de la relance avec une cause du crash démontrée.
La PR #46 a un run CI réussi et un run en échec `network parity` ; pas de
modification de cette PR ni nouvelle campagne ENet dans cette branche.

## Historique du diagnostic initial des dépendances (avant correction)

- Nexus Resonance v1.2.0, tag `8e5a75c36ca767e61aad12ffaf2da809a184a8df`,
  archive officielle SHA-256 `5769023aad0136a9731c1255c90533bfe48c429962adf4586f433b39e69ed652`
  vérifié. MIT côté addon ; Steam Audio 4.8.1 affiché au démarrage ; audit
  des licences transitives à faire. Test en projet isolé Bubblewrap, réseau
  désactivé, HOME temporaire, sans modification du jeu. Import, enregistrement
  des classes et initialisation du runtime réussis sous Godot 4.7.2.
  **Rendu bloqué** : même WAV 1 s, même émetteur à 10 m, même bus Effects ;
  sans configuration Resonance : énergie G 252,57 / D 88,74 ; avec traitement
  natif : zéro sur Effects et Master, `mix_calls=0`, même en forçant STREAM.
  Un appel à `get_playback_position` a émis `Required virtual method
  ResonanceStreamPlayback::_get_playback_position must be overridden`.
  Cause exacte non démontrée (compatibilité binaire/API ou initialisation).
  Vérifier la construction depuis sources avec API Godot 4.7, puis répéter le
  contrôle positif, avant tout test de qualité. Journaux et scripts du projet
  jetable dans `build/audio-native-qualification/nexus/`. Aucun binaire ajouté
  à l'arbre versionné. [Source et release](https://github.com/undomick/godot-nexus-resonance/releases/tag/v1.2.0).
- OMG Audio : commit identifié `4f8ff13e48fb9e96a59b0b1a607b9d33ac01a869`,
  licence Apache-2.0, extension `omg-godot` et Godot Rust 0.5 documentés,
  pas d'archive binaire Godot trouvée dans les releases consultées ; compiler
  avec Cargo.lock, auditer dépendances et HRIR, tester dans un projet isolé.
  Cargo/rustc 1.95 présents ; aucune compilation ni rendu réalisé pour ce
  candidat. [Source](https://github.com/JustGoscha/omg-audio/tree/4f8ff13e48fb9e96a59b0b1a607b9d33ac01a869).

Décision de moteur : **ouverte**. A4 air/eau et migration gameplay suspendus
jusqu'au choix fondé sur les mesures A3.11 ; aucun fallback permanent ajouté.


## Checkpoint expérimental du 9 décembre 2026

### Reproduction des mesures communes

```sh
TOOLS=prototypes/fps-sandbox/tools/acoustics
python3 "$TOOLS/acoustic_campaign.py" --out build/acoustic-campaign-new
python3 -m unittest discover -s "$TOOLS" -v
python3 "$TOOLS/benchmark_run.py" --out build/acoustic-load-new --warmup 1 --seconds 3 --workload staggered burst continuous_direct
python3 "$TOOLS/physical_reference.py"
```

Les sorties doivent être nouvelles. Pour le protocole de qualification long,
utiliser `--warmup 10 --seconds 30` et trois répertoires de répétition par
configuration. Le screening court n'est pas cette qualification.
Pour le rejeu, `acoustic_campaign.py --reference <campagne> --out <nouveau>
--adapter python3 <pilote> ...` passe le snapshot et le stimulus au pilote.
`compare_captures.py --reference <campagne> --candidate <captures> --out <json>`
contrôle la géométrie, les positions/orientations, la fréquence et les octets
PCM. Il ne valide pas l'équivalence des lois de propagation ou du SPL :
chaque adaptateur doit déclarer sa correspondance de gain et ses options.
Voir les README des candidats pour les commandes propres à leur build.
Les scripts natifs restent hors import Godot (`tools/acoustics/.gdignore`).

### Référence A3 — résultats de la deuxième campagne

22 captures non nulles des 15 environnements, sans frames rejetées par le
tampon, 44,1 kHz. Les mesures d'intégrité et de décroissance sont indépendantes :
une capture valide peut ne fournir aucun T20/T30/T60 valide. La pièce fermée
conserve 97,34 % de l'énergie dans les 50 premières ms, la pièce ouverte
98,99 %, la pièce tournée 97,76 %. Le direct champ libre est à 100 % ;
les ILD gauche/droite sont ±3,93 dB et l'ITD est nul. Aucune preuve de
localisation perceptive en élévation. Les portes étroites partielles et fermées
ont la même réponse dans le snapshot testé : limite du modèle de détour.

La sonde `acoustic_door_transition_probe.gd` joue un signal continu et déplace
physiquement la porte sur 7 s (1 s fermée, 2 s ouverture, 1 s ouverte,
2 s fermeture, 1 s fermée). Le direct A2 produit des puissances moyennes
3,09086519e-6 / 2,078790084e-5 / 3,091305e-6 aux plateaux respectifs,
soit +8,28 dB à l'ouverture et retour au niveau initial. Capture 307200
frames, 0 rejet. Cela ne valide pas une transition wet continue.

```sh
out="$PWD/build/acoustic-door-new"; mkdir -p "$out"
XDG_DATA_HOME="$(mktemp -d)" godot --headless --audio-driver Dummy \
  --max-fps 60 --path prototypes/fps-sandbox --script res://tests/acoustic_door_transition_probe.gd -- --out="$out"
```

### Screening de charge (entrepôt, 1 s + 3 s, 60 Hz)

Ryzen 7 2700, Linux, Godot 4.7.2 Dummy, hôte en charge concurrente.
Cercle rayon 10 m, alternance y 1,4/3 m, auditeur mobile, impulsions
échelonnées : une par source/s. Les gains sont faibles mais les mappings
natif/GDScript ne sont pas identiques. Les chiffres ci-dessous comparent des
observations, pas des durées de thread équivalentes. Les émetteurs logiques
ne sont pas tous des voix actives simultanées.

| Sources | A3 capture | A3 callback physique P95 ms | A3 RSS Mio | OMG capture | OMG tick sim moyen ms | OMG RSS Mio | OMG dérive audio s |
|---:|---|---:|---:|---|---:|---:|---:|
| 8 | valide | 1,891 | 138,7 | invalide | 52,00 | 228,6 | -0,713 |
| 16 | valide | 2,206 | 138,9 | invalide | 76,70 | 285,9 | -0,875 |
| 32 | valide | 2,763 | 138,5 | invalide | 128,82 | 326,5 | -1,154 |
| 64 | valide | 3,681 | 139,1 | invalide | 291,77 | 414,1 | -1,421 |
| 128 | valide | 5,488 | 139,1 | invalide | 304,36 | 462,7 | -1,560 |

A3 accepte les 24/48/96/192/384 événements ; à 128, 24 événements indirects
sont dégradés, et le maximum de voix directes échantillonnées est 28. Les
rafales ont respectivement 18/42/90/186/378 événements indirects dégradés ;
0/0/48/144/336 passages en secours direct. En continu direct, 8–64 valides,
128 invalide (-0,401 s de dérive, seuil commun 0,4 s). Total 14/15 captures
valides lors du screening A3. Le runner conserve maintenant explicitement
les cas invalides et quitte avec un statut non nul si un cas échoue.

OMG : les 5 essais sont invalides au seuil temporel, malgré un signal non
nul et aucun rejet du tampon Godot. Le compteur natif de fallback représente
des calculs dans le callback lorsque le ring est court, pas nécessairement
des silences. 24 voix au maximum dans le budget testé, CPU qualité 2 ;
GPU, budgets réduits et hôte au repos restent à qualifier. Les métriques
RSS sont celles du processus entier (GNU time), pas du seul moteur audio.
Les P95 A3 délimitent les callbacks de script physiques ; les temps OMG
sont des stats natives échantillonnées, susceptibles de répéter la dernière
valeur. Pas de DSP isolé, VRAM ni latence matérielle mesurés. Pas de classement
CPU entre ces métriques hétérogènes.

### Qualification des extensions (mise à jour du diagnostic initial)

- Nexus 1.2.0 : compilation Linux depuis le source épinglé, API godot-cpp
  4.4, SDK 4.8.1 avec bibliothèque Phonon de l'archive officielle. Le silence
  sans triangles provenait du garde-fou `is_simulating()` et non d'une preuve
  d'incompatibilité globale de l'ABI. Patch versionné + deux méthodes de
  position de lecture ; rebuild validé. Six directions sans géométrie
  émettent un signal natif. Le binaire officiel non modifié avec scène vide
  reste un contrôle négatif, le même avec sol artificiel un contrôle positif.
  Le patch est expérimental, pas distribué en jeu. Voir
  `tools/acoustics/nexus/README.md` pour les preuves et limites.
- OMG Audio : compilation native Linux verrouillée et offline en sandbox,
  13 captures réelles, 9 comparables au contrat commun, 4 invalides à cause
  de durée de capture insuffisante, 9 manquantes. Gauche/droite ILD +16,10 /
  -12,79 dB, ITD +612 / -408 µs ; face +5,27 dB à investiguer. Porte ouverte
  2,67× l'énergie de la porte fermée. Les valeurs RT60 internes de la simulation
  ne constituent pas une mesure de la réponse impulsionnelle. La géométrie
  est rejouée sous forme de snapshots statiques : transition continue native
  non démontrée. Un objet non libéré à la fermeture est signalé par Godot.
  Voir `tools/acoustics/omg/README.md` pour recettes et licences.

### Référence physique (préparation A3.12)

`tools/acoustics/materials/reference-materials.json` distingue 10 surfaces
à pertes effectives par octave (pyroomacoustics v0.10.0, source épinglée)
et 8 exemples SDK Steam Audio (400/2500/15000 Hz). Aucun coefficient manquant
n'est inventé. Pertes effectives de salle ≠ absorption intrinsèque plus
transmission séparée ; les presets SDK ne constituent pas des mesures de
constructions précises. `physical_reference.py` fournit le partitionnement
d'énergie, amplitudes de pression dans un milieu identique, estimation
Sabine/Eyring et absorption atmosphérique ISO 9613-1 pure tone. Les tests
vérifient conservation, domaine et valeurs de référence. Exemple théorique,
pièce béton lisse fermée 10×4×10 m à 20 °C / 50 % HR : 7,22 s (Sabine) à
1 kHz avec absorption de l'air, 0,728 s de vol à 250 m. Aucune de ces valeurs
n'est une mesure in-game ni un nouveau réglage. Le mix artistique reste intact.

Le checkpoint est décrit dans l'[ADR provisoire](../adr/0007-acoustic-native-qualification.md).


### Complément : replay Nexus commun et régression

Le pilote `tools/acoustics/nexus/capture.py` implémente la même frontière CLI
que le pilote OMG. Quatre replays Nexus patché passent les contrôles d'intégrité
et de correspondance des entrées : champ gauche, porte ouverte/fermée, pièce
fermée. Champ gauche ILD +16,51 dB et ITD +340 µs. Les deux états de porte ont
une énergie identique (2,36523e-8), malgré 36 triangles ; pathing désactivé.
Pièce fermée (72 triangles) : toute l'énergie dans les premières 50 ms,
aucun T20/T30/T60 valide. Réflexions tardives, diffraction et transition
native ne sont donc pas démontrées. Pas de mesure Nexus 8–128 dans ce lot.

Régression Godot 4.7.2 complète via `tests/run_all.sh` : 1 557 assertions
(43 suites locales, 13 scénarios ENet), sortie 0. `network parity` et
`network parity-degraded` passent 22/22 chacun sur cette exécution.
Import via runner réussi ; pas de nouvelle causalité du segfault OGG initial.
20 tests Python réussis. Preuves locales sous `build/audio-a38-v2/` et
`build/audio-native-qualification/`. Pas de validation Windows ni écoute
humaine de ces extensions sur périphérique réel.

## Reprise expérimentale — intégrité du runner et événements

Pour recalculer les **mêmes PCM bruts** avec l'analyseur courant, sans écraser
les captures ni les anciens rapports :

```sh
python3 prototypes/fps-sandbox/tools/acoustics/acoustic_campaign.py \
  --reanalyze-existing build/audio-a38-v2/captures \
  --out build/audio-a38-reanalysis-new
```

Le nouveau dossier de sortie doit ne pas exister. Chaque configuration reçoit
un rapport, même si la lecture, le processus natif, la vérification des
fixtures ou l'analyse échoue. La campagne **continue** ; `campaign.json`
conserve les erreurs, le code de sortie `2` signale une campagne terminée
avec au moins une capture invalide. Les fichiers PCM d'origine ne changent pas.
Le runner de charge préserve aussi le rapport original malformé sous
`report.invalid-original.json` et marque explicitement invalide le profil
GNU time absent, tronqué ou non fini ; aucune valeur CPU/RSS n'est inventée.

La préparation réversible A3.13–A3.14 est détaillée dans
[la référence des événements et de la tête](acoustic-event-reference.md).
Le contrat et ses calculs de vol/directivité restent **hors ligne** ; ni les
événements réseau ni les sons de gameplay ne sont migrés. Le délai ajouté au
feedback local reste zéro dans cette référence. Une horloge commune et une
écoute sur casque restent indispensables avant toute mise en jeu.

## Checkpoint de qualification native — deuxième passage Linux

Les mesures suivantes proviennent de PCM effectivement émis sous Godot
4.7.2 sur le Ryzen 7 2700 et la capture numérique `Dummy`. La machine
exécutait aussi des processus interactifs ; cela interdit d'extrapoler les
résultats à une cible de production isolée. Les critères de durée, de signal
et d'intégrité ne sont pas modifiés pour faire passer les candidats.

### Réanalyse des captures GDScript

Sans nouvelle restitution ni écrasement des originaux :
`build/audio-a38-v3/reference-reanalysis/campaign.json` contient 22/22
captures avec signal et intégrité valides, 18/22 diagnostics binauraux
valides et aucune estimation large bande EDT, T20, T30, T60 valide. Ce résultat
est indépendant de la réussite des traitements acoustiques avancés ; un
signal réel ne garantit pas une décroissance résolue.

### Nexus — les réflexions parviennent enfin à la sortie

Dans la configuration précédente, Nexus créait ou déplaçait son bus humide
en amont de `Effects` ; or Godot traite les envois de bus de droite vers la
gauche. Le nouveau probe pré-crée le bus humide **après** `Effects`, vérifie
son envoi vers `Effects` et enregistre à la fois le mix final et le wet isolé.
Le changement est limité au banc natif ; ni le bus de production ni le
correctif source historique de Nexus ne sont modifiés.

Pour une pièce fermée, on mesure maintenant une énergie L+R totale
~0,005132, dont ~0,001137 sur le wet isolé. Le wet se prolonge jusqu'à
~2,26 s après le début du signal. Analyse du wet seul : EDT estimé
~0,473 s (R² ~0,992 sur 9 points) ; T20/T30/T60 **invalides**. Sur le mix
final, même l'EDT reste invalide selon les critères stricts. La durée
d'activité wet ne constitue pas un RT60.

Avec les mêmes snapshots et stimulus, l'énergie finale de porte fermée
est ~`2.3652445e-8`, contre ~`1.5355067e-7` ouverte, soit ~6,49× ou
+8,12 dB. Le même phénomène apparaît pour les traceurs Default et Embree.
La ligne directe reste bloquée dans les deux positions : la différence vient
du retour indirect, pas d'une preuve de pathing. La géométrie mobile est
échantillonnée en snapshots ; pas de validation d'une porte qui se déplace
continûment pendant la restitution. Les probes précalculées de pathing
restent à construire/valider avant de parler de diffraction physique.

Pour la charge commune d'entrepôt (1 s chauffe, 3 s mesure, 60 Hz,
réflexions 128 rayons), la matrice native Nexus présente :

| Émetteurs | Dérive audio / mur s | État |
|---:|---:|---|
| 8 | -0,585 | Invalide : horloge |
| 16 | -0,956 | Invalide : horloge |
| 32 | -1,246 | Invalide : horloge |
| 64 | -1,815 | Invalide : horloge |
| 128 | -2,315 | Invalide : horloge et comptage |

Tous ces cas ont une sortie numérique non nulle, mais aucun ne passe le seuil
absolu de 0,4 s. Les compteurs de convolution et de simulation donnent des
indices de coût mais ne sont pas des profils indépendants des threads ou des
échéances matérielles. Un essai diagnostique supplémentaire à 8 sources et
16 rayons reste invalide (dérive -0,678 s) ; baisse des rayons et baisse
de fidélité ne suffisent donc pas à valider ce contexte d'exécution.

### OMG — réglage CPU allégé et disponibilité GPU

La campagne OMG CPU initiale qualité 2/budget 1 (voir plus haut) échouait.
Un second screening explicitement **moins fidèle** utilise qualité 0,
budget de rendu 0, 128 rayons, deux rebonds, 16 rayons tardifs et maintient
la diffraction/les fixtures. Toujours 8–128 sources dans le même entrepôt :

| Émetteurs | Dérive s | Tick natif moyen échantillonné ms | État |
|---:|---:|---:|---|
| 8 | -0,864 | 13,59 | Invalide |
| 16 | -1,096 | 23,91 | Invalide |
| 32 | -1,061 | 32,23 | Invalide |
| 64 | -1,514 | 45,53 | Invalide |
| 128 | -1,444 | 45,14 | Invalide |

Les cinq cas produisent du signal, sans rejet du tampon Godot, mais pas
une restitution temps réel selon la condition de durée. Le compteur natif de
fallback signale du calcul dans le callback, pas des trames prouvées perdues.

La première tentative GPU a été muette faute de disponibilité vérifiée.
Après attente dédiée de ~5,7 s et exposition des seuls nœuds de périphériques
nécessaires dans le sandbox, le backend a déclaré `compute=gpu` avec des ticks
GPU terminés ; **un vrai signal stéréo** a été capturé à 8 sources. La dérive
reste -0,817 s/3 s (invalide). Le backend ne révèle pas l'identité de
l'adaptateur (GPU physique versus fallback logiciel), ni sa VRAM ; un panic
EGL à la fermeture figure dans les logs. Aucune matrice GPU complète
réalisée. Le biais HRTF en champ frontal d'environ +5,27 dB est reproductible
et inexpliqué. Le nettoyage explicite des ressources du probe OMG supprime
le warning de fuite dans les essais CPU contrôlés ; ce constat ne garantit
pas une absence de fuite en production ou après usage GPU.

### Conclusion provisoire

Le chemin Nexus de retour humide fonctionne **réellement** et les portes
affectent ses sorties. OMG fonctionne aussi en mode CPU et peut initialiser
son mode GPU, mais aucune des configurations comparées ne tient actuellement
la synchronisation audio sous les charges mesurées. **Aucun candidat n'est
retenu.** Il manque pathing, transitions continues, mesures longues sur hôte
calme, charges simultanées/continues comparables, profilage séparé du DSP,
latence avec loopback, Windows, écoute casque et licences de redistribution.
La PR #46 et le runtime acoustique en production restent inchangés.
