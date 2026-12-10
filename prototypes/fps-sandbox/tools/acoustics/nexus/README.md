# Nexus Resonance — qualification native isolée (A3.9, issue #48)

## État des preuves

**Nexus Resonance 1.2.0 produit réellement du son binaural sur Godot 4.7.2.** La version officielle et la compilation locale de la source fonctionnent avec une géométrie acoustique enregistrée : six directions capturées sur le bus `Effects` pré-limiteur, zéro frame perdue, jusqu'à `88` appels de mixage pendant la réponse d'une seconde. La gauche et la droite présentent une inversion nette de l'énergie entre oreilles. L'indice est une **preuve de spatialisation directionnelle**, pas encore une validation quantitative de la qualité HRTF.

**Cause établie du premier silence :** le smoke original n'avait aucun triangle acoustique. Pour le traceur Steam Audio intégré, `ResonanceServer::is_simulating()` retourne `false` lorsque `global_triangle_count == 0`. Ainsi, `ResonancePlayer` ne pousse jamais ses paramètres au `ResonanceStreamPlayback` ; sa méthode `_mix` est bel et bien appelée par Godot, mais reste silencieuse avant le compteur `mix_calls`. Dans l'arbre source compilé, les traces expérimentales montrent `gate=0`, `base=1`, `teardown=0`, puis `gate=1` et des données audio après ajout d'une géométrie. Ce défaut était **distinct d'une incompatibilité ABI du moteur**.

Le patch expérimental et reproductible [`nexus-1.2.0-godot-4.7.2.patch`](nexus-1.2.0-godot-4.7.2.patch) permet aussi la **simulation directe dans une scène sans aucun triangle**, puisque Steam Audio accepte la simulation dans un monde vide. Avec ce patch, le cas « field sans géométrie » capture du vrai son binaural à 0 triangle, `mix_calls=88`. Le patch ajoute deux surcharges `_get_playback_position()` qui manquent à l'extension upstream et évitent l'erreur Godot `Required virtual method ... must be overridden`. La validation porte sur `ResonanceStreamPlayback` ; le cas de lecture de reverb conserve un retour neutre `0.0` mais n'a pas été sollicité isolément.

Les résultats sont issus de véritables captures `AudioEffectCapture` (fichiers PCM bruts), avec contrôles Godot et passthrough. Ils sont conservés dans le dossier **ignoré de Git** `build/audio-native-qualification/nexus/captures/`. Toute mesure native silencieuse est marquée **invalide**.

### Résultats capturés (44 100 Hz, 1 s)

| Source (m) | Cas | Énergie L | Énergie R | Appels `_mix` instrumentés | Validité |
|---|---|---:|---:|---:|---|
| `[-8, 0, -6]` | Officiel + sol acoustique éloigné | 0.000295 | 0.000004 | 88 | oui |
| `[8, 0, -6]` | Officiel + sol acoustique éloigné | 0.000003 | 0.000296 | 88 | oui |
| `[0, 0, -10]` | Officiel + sol acoustique éloigné | 0.000040 | 0.000065 | 88 | oui |
| `[0, 0, 10]` | Officiel + sol acoustique éloigné | 0.000039 | 0.000032 | 88 | oui |
| `[0, 8, -6]` | Officiel + sol acoustique éloigné | 0.000038 | 0.000066 | 88 | oui |
| `[0, -8, -6]` | Officiel + sol acoustique éloigné | 0.000059 | 0.000045 | 88 | oui |
| `[-8, 0, -6]` | Officiel, scène **vide** | 0.0 | 0.0 | 0 | **non** |
| `[-8, 0, -6]` | Source patchée, scène **vide** | 0.000295 | 0.000004 | 88 | oui |
| `[8, 0, -6]` | Source patchée, scène **vide** | 0.000003 | 0.000296 | 88 | oui |

Les captures officielles avec géométrie s'appellent `prebuilt-geom-<direction>-final` ; celles sans géométrie, `source-patched-empty-<direction>` (plus `source-patched-empty-virtual-left` après correction de l'API). Un `ResonanceStaticGeometry` sous un `BoxMesh` de `200 × 0,5 × 200` m centré sur `(0,-20,0)` est utilisé uniquement pour amorcer la version officielle. Cette géométrie **ne fait pas partie** du scénario « field » de la campagne A3.8 : on ne doit pas déclarer cette capture comparable aux scènes vides de référence. La variante patchée avec `--geometry=none` ne contient aucun fixture acoustique.

## Versions et dépendances épinglées

- Godot : `4.7.2.stable.official.ed1daf0bf` ; système de test : Linux x86_64.
- Source Nexus : `https://github.com/undomick/godot-nexus-resonance`, tag `v1.2.0`, commit `8e5a75c36ca767e61aad12ffaf2da809a184a8df`, licence MIT.
- Source `godot-cpp` par sous-module : `507ed9d840c01a3c5b2a39af8bb4000bfac30bf5` ; API du `SConstruct` upstream : `4.4`. **Compilation source et lectures réelles réussies sous Godot 4.7.2**, sans régénérer les bindings avec l'API 4.7.
- SDK Valve Steam Audio : `v4.8.1`, licence Apache-2.0 ; bibliothèques Linux directement issues de l'archive officielle de Nexus 1.2.0.
- SCons isolé : `v4.10.0` (`7e1b28f44c70116b78abaa011ede5dcbc65ad8d1`) ; aucune installation globale.
- Archive Nexus `nexus_resonance-v1.2.0.zip` : SHA-256 `5769023aad0136a9731c1255c90533bfe48c429962adf4586f433b39e69ed652`.
- Bibliothèque Nexus distribuée `libnexus_resonance.so` : SHA-256 `b5aa6a6c83787b6e986d4ebb38d8f7eda7feaeb2e92adbb9a6658c5a063621b6`.
- Bibliothèque Valve fournie `libphonon.so` : SHA-256 `faf7c4d69e0f104366f6553cda38d3f946f761f7db223baf12663f6fbf2387da`.

## Reproduire la capture, sans toucher au prototype

L'archive officielle a été décompressée dans `build/audio-native-qualification/nexus/project/addons/nexus_resonance`, avec un projet Godot isolé `build/audio-native-qualification/nexus/project/project.godot`. Le lanceur place uniquement le script de test dans ce projet et exige un dossier de sortie vide.

```bash
cd /chemin/vers/Ostravon-acoustic-spike
ROOT="$PWD/build/audio-native-qualification/nexus/captures"
mkdir -p "$ROOT"
bash prototypes/fps-sandbox/tools/acoustics/nexus/run_probe.sh godot left "$ROOT/control-left"
bash prototypes/fps-sandbox/tools/acoustics/nexus/run_probe.sh passthrough left "$ROOT/passthrough-left"
bash prototypes/fps-sandbox/tools/acoustics/nexus/run_probe.sh nexus left "$ROOT/nexus-with-floor-left" floor
python3 prototypes/fps-sandbox/tools/acoustics/nexus/verify_capture.py "$ROOT/control-left" "$ROOT/passthrough-left" "$ROOT/nexus-with-floor-left"
# Contrôle négatif intentionnel : binaire officiel et zéro triangle (code retour 2)
bash prototypes/fps-sandbox/tools/acoustics/nexus/run_probe.sh nexus left "$ROOT/nexus-empty-failing" none
```

`run_probe.sh nexus` et `verify_capture.py` se terminent avec le code **2** si la capture native est muette, ce qui est volontaire. Ne relancer qu'avec un **nouveau dossier vide** pour préserver les preuves précédentes. Le quatrième argument du lanceur choisit la géométrie `floor` (par défaut) ou `none` (scène vide). Le cinquième `true|false` active l'essai explicite de la méthode virtuelle de position de lecture après correction.

Le stimulus respecte le contrat du laboratoire A3.8 : une seule impulsion **PCM16 mono, amplitude 4096**, à **50 ms** dans un clip de **120 ms**, au taux de mixage Godot effectivement observé. Chaque dossier contient `stimulus.s16le`, `baseline.f32le` (1 s), `response.f32le` (1 s), `metadata.json` (schéma v1) ; le journal adjacent `<dossier>.log` contient les messages de démarrage. Le format f32le est une paire stéréo intercalée par frame. `verify_capture.py` relit les octets, vérifie les longueurs, la validité numérique, le stimulus, les frames perdues et l'énergie annoncée. Il refuse les captures silencieuses et, pour Nexus, `mix_calls<=0`. Les mesures instrumentées sont lues en fin de fenêtre de réponse, pour ne pas classer à tort comme invalide un lecteur qui démarre après 60 ms.

## Compilation isolée depuis les sources

L'arbre upstream, les dépendances, les objets `.o`, les logs et les bibliothèques restent exclusivement dans `build/audio-native-qualification/nexus/`. Ces commandes supposent un compilateur C++ local, `git`, `python3`, Godot et une archive Nexus officielle vérifiée. Le script `SConstruct` upstream épingle `api_version="4.4"` : une compilation 4.7 spécifique nécessite de l'adapter explicitement dans cette **copie ignorée de Git** après comparaison d'API.

```bash
cd /chemin/vers/Ostravon-acoustic-spike
NATIVE="$PWD/build/audio-native-qualification/nexus"
git clone --depth 1 --branch v1.2.0 https://github.com/undomick/godot-nexus-resonance.git "$NATIVE/upstream"
git -C "$NATIVE/upstream" submodule update --init --depth 1 src/lib/godot-cpp
git clone --depth 1 --branch 4.10.0 https://github.com/SCons/scons.git "$NATIVE/scons-src"
mkdir -p "$NATIVE/upstream/src/lib/steamaudio/include" "$NATIVE/upstream/src/lib/steamaudio/lib/linux-x64"
curl -fsSL https://raw.githubusercontent.com/ValveSoftware/steam-audio/v4.8.1/core/src/core/phonon.h -o "$NATIVE/upstream/src/lib/steamaudio/include/phonon.h"
curl -fsSL https://raw.githubusercontent.com/ValveSoftware/steam-audio/v4.8.1/fmod/include/phonon/phonon_version.h -o "$NATIVE/upstream/src/lib/steamaudio/include/phonon_version.h"
cp "$NATIVE/project/addons/nexus_resonance/bin/linux/libphonon.so" "$NATIVE/upstream/src/lib/steamaudio/lib/linux-x64/libphonon.so"
cd "$NATIVE/upstream"
PYTHONPATH=../scons-src python3 ../scons-src/scripts/scons.py platform=linux target=template_release build_tests=0 -j3 > ../build-1.2.0-api4.4.log 2>&1
```

La compilation **a réussi sans modifications** pour le scénario avec géométrie (journal `build-1.2.0-api4.4.log`). Pour corriger le cas vide et la méthode de lecture :

```bash
cd "$NATIVE/upstream"
git apply --check /chemin/vers/Ostravon-acoustic-spike/prototypes/fps-sandbox/tools/acoustics/nexus/nexus-1.2.0-godot-4.7.2.patch
git apply /chemin/vers/Ostravon-acoustic-spike/prototypes/fps-sandbox/tools/acoustics/nexus/nexus-1.2.0-godot-4.7.2.patch
PYTHONPATH=../scons-src python3 ../scons-src/scripts/scons.py platform=linux target=template_release -j3 > ../build-1.2.0-empty-and-virtual.log 2>&1
cd /chemin/vers/Ostravon-acoustic-spike
cp -a "$NATIVE/project" "$NATIVE/project-src-api44"
cp "$NATIVE/upstream/addons/nexus_resonance/bin/linux/libnexus_resonance.so" "$NATIVE/project-src-api44/addons/nexus_resonance/bin/linux/libnexus_resonance.so"
NEXUS_PROJECT="$NATIVE/project-src-api44" bash prototypes/fps-sandbox/tools/acoustics/nexus/run_probe.sh nexus left "$NATIVE/captures/patched-empty-left" none true
python3 prototypes/fps-sandbox/tools/acoustics/nexus/verify_capture.py "$NATIVE/captures/patched-empty-left"
```

La bibliothèque originale reste intacte ; on teste la version patchée dans `project-src-api44`. Le correctif a compilé et le contrôle de position de lecture a renvoyé un résultat fini sans erreur moteur. Ne pas substituer un `ResonancePlayer` en mode `passthrough` au moteur spatial : cela mesurerait le traitement Godot.

## Défaut d'API secondaire corrigé expérimentalement

Dans la source 1.2.0, `ResonanceStreamPlayback` et `ResonanceReverbPlayback` ne surchargent pas `_get_playback_position()`, méthode virtuelle requise par Godot 4.7.2. La version officielle émet une erreur à son appel ; le patch ajoute la délégation à la lecture audio de base ou une position neutre pour le bus reverb. L'essai `source-patched-empty-virtual-left` valide l'appel sur le flux principal (`0.002902 s` après ~60 ms d'exécution), sans erreur native. Cette correction est indépendante du blocage `is_simulating()`.

## Portée et limites

Le smoke initial désactive réflexions, occlusion, transmission, absorption de l'air et pathing pour qualifier d'abord un chemin binaural direct. Les six positions (gauche, droite, face, arrière, dessus, dessous) donnent maintenant des signaux non nuls. Le scénario `floor` est une géométrie artificielle qui doit rester **distincte** des 15 scènes A3.8.

**Replay de référence « field » réellement effectué :** le script accepte `--reference=/chemin/absolu/vers/build/audio-a38-v2/captures/00-field-left` avec `--geometry=none` et reprend la position, les fixtures (vide), le stimulus PCM d'origine, la fréquence et les **3 secondes** de capture. Avec la bibliothèque patchée, le dossier `build/audio-native-qualification/nexus/captures/source-field-reference-left` contient `response.f32le` non nul (`mix_calls=193`) et passe **sans exception** la vérification `acoustic_campaign.verify_replay(reference, target)` (correspondance stricte des métadonnées et octets du stimulus). Commande employée :

```bash
cd /chemin/vers/Ostravon-acoustic-spike
godot --headless --audio-driver Dummy --max-fps 60 \
  --path "$PWD/build/audio-native-qualification/nexus/project-src-api44" \
  -s res://nexus_probe.gd -- \
  --out="$PWD/build/audio-native-qualification/nexus/captures/source-field-reference-left" \
  --mode=nexus --direction=left --geometry=none \
  --reference="$PWD/build/audio-a38-v2/captures/00-field-left"
```

Pour ce replay, le script prend en charge les `BoxMesh` statiques et dynamiques des snapshots et les matériaux prédéfinis Nexus `concrete`, `metal`, `wood`, `fabric`, mais les premières captures de pièces et portes sont décrites ci-dessous, sans validation complète de leur acoustique. Les presets Steam Audio ne sont pas un étalonnage certifié du modèle de surfaces du laboratoire. Le script ne prétend pas appliquer les mêmes algorithmes de contournement/reflets et ne mesure pas encore le coût de charge à grande échelle. Le lanceur `capture.py` réalise maintenant ce contrat dans un projet temporaire Bubblewrap. Les `max_block_time_us` et `block_time_total_us` du smoke constituent une instrumentation locale ponctuelle, pas un profil de charge ni une mesure de latence de bout en bout.


## Rejeu commun isolé : quatre captures valides

Après la correction, `capture.py` a été exécuté sur les quatre snapshots
A3.8 champ gauche, porte ouverte, porte fermée et pièce béton fermée.
Le contrat strict de géométrie/stimulus et l'analyseur commun ont accepté
les quatre captures ; aucun rejet de trame. Le SHA-256 du binaire reconstruit
observé est `42ace483c7d52fd21254d0ea23ece6f235c9f8e2da173b4b381f696fc28f5db0`.
Champ gauche : ILD +16,51 dB, ITD +340 µs, 0 triangle. Portes : 36 triangles,
128 rayons de réflexion configurés, **énergie identique** ouverte/fermée
(2,36523e-8), pathing désactivé. Ce cas ne valide donc pas le contournement.
Pièce fermée : 72 triangles, énergie 0,0039213 ; 100 % dans les premières
50 ms, aucune décroissance valide. Aucun effet tardif prouvé par cette
capture. Ne pas confondre activation d'une option et effet mesuré.

```sh
TOOLS=prototypes/fps-sandbox/tools/acoustics
python3 "$TOOLS/acoustic_campaign.py" --reference build/audio-a38-v2/captures \
  --out build/nexus-replay-new --case 00-field-left --case 04-door-open \
  --case 04-door-closed --case 05-room-closed \
  --adapter python3 "$TOOLS/nexus/capture.py" --godot "$GODOT_BIN"
```

La bibliothèque chargée par le pilote est celle du projet `project-src-api44`
préparé ci-dessus ; son digest est enregistré dans les métadonnées. Le pilote
copie le projet dans un répertoire temporaire, monte l'entrée en lecture seule,
isole HOME et réseau, et n'écrit que la sortie et son projet jetable. La licence
MIT upstream est conservée à côté du patch. Les licences/NOTICE de Phonon,
HRTF et bibliothèques liées restent à inventorier avant redistribution.

## Complément A3.9 : sortie de réverbération réellement capturée

Le pilote précédent ne mesurait pas la sortie de convolution : le helper
upstream `resonance_runtime_bus.gd` crée le bus humide puis le déplace à
l'index 1, devant le bus Effects. Or Godot mixe les bus de droite à gauche
et leur destination doit être située à gauche. Le probe crée désormais
`Effects` (index 1) puis `ResonanceWet` (index 2) avant le runtime Nexus,
qui réutilise le bus existant et installe son `ResonanceAudioEffect`.
Le bus humide envoie vers Effects ; le probe vérifie l'ordre et capture
séparément la sortie humide après l'effet. Aucun changement de la
bibliothèque native par rapport au SHA-256 indiqué ci-dessus.

Captures nouvelles sous `build/audio-native-qualification/nexus/wet-routing-v2/`,
avec mêmes fixtures, poses, fréquence et stimulus que la référence A3.8.
Les cinq cas passent `verify_capture.py` et
`acoustic_campaign.verify_replay` ; aucun frame rejeté sur les deux bus.
Le niveau est numérique, non calibré en SPL.

| Cas | Traceur effectif | Énergie combinée | Énergie humide seule |
|---|---|---:|---:|
| Porte fermée | Default | 2,36524e-8 | 3,20408e-15 |
| Porte ouverte | Default | 1,53551e-7 | 1,29898e-7 |
| Porte fermée | Embree | 2,36524e-8 | 3,20408e-15 |
| Porte ouverte | Embree | 1,53551e-7 | 1,29898e-7 |
| Pièce fermée | Default | 0,00513194 | 0,00113711 |

Ouverture : énergie combinée ×6,49 (+8,12 dB). Les deux snapshots de porte
ont une occlusion directe de 0 et une transmission [0,05, 0,02, 0,01] :
la ligne source-auditeur x=0 traverse le mur même lorsque la porte à x=3
est ouverte. La différence mesurée provient donc des réflexions ; elle ne
démontre pas une transition de porte en temps réel ni le pathing. La scène
Embree est réellement initialisée (pas de fallback).

Pièce fermée : 524 288 frames à 44 100 Hz ; fond humide nul, signal humide
au-dessus de 1e-5 jusqu'à environ 2,26 s après le début de capture. 95,546 %
de l'énergie combinée dans les premières 50 ms après onset. L'analyse
broadband commune `acoustic_metrics.measure_decay` rejette EDT combiné
(fenêtre insuffisante) et T20/T30/T60 (intervalles non résolus). Sur la
sortie humide isolée, EDT extrapolé 0,473 s (R² 0,992, 9 points) ; T20,
T30, T60 restent invalides. Tous les EDT/T20/T30/T60 combinés des portes
sont invalides. Les résultats broadband sont conservés dans
`broadband-decay.json` de chaque capture. Une queue perceptible ne
constitue pas une mesure RT60.

Le pathing de Nexus exige un batch de probes précalculées contenant les
données de chemins (`resonance_player_config.gd`, `resonance_server_sources.cpp`,
`inputs.pathingProbes`). Aucun batch n'est chargé ici ; pathing désactivé.
Les API de bake existent, mais il n'y a pas de validation de contournement
par probes ni de mise à jour dynamique continue dans ce lot.

Pour reproduire les captures (binaire Godot natif ELF, pas le wrapper shell) :

```sh
TOOLS=prototypes/fps-sandbox/tools/acoustics
BASE=build/audio-native-qualification/nexus/wet-replay-new
for case in 04-door-open 04-door-closed 05-room-closed; do
  for tracer in default embree; do
    mkdir -p "$BASE/$case-$tracer"
    python3 "$TOOLS/nexus/capture.py" --godot "$GODOT_BIN" \
      --reference "build/audio-a38-v2/captures/$case" \
      --out "$BASE/$case-$tracer" --tracer "$tracer"
  done
done
python3 "$TOOLS/nexus/verify_capture.py" "$BASE"/*/
```

Le pilote dispose aussi de contrôles diagnostiques explicites
`--static-snapshot` et `--reflection-type` (0 convolution, 1 paramétrique,
2 hybride), non qualifiés ici ; le contrôle statique ne prouve pas une
géométrie dynamique et ne doit pas être présenté comme un replay comparable.

## A3.11 — screening de charge natif, Linux

Le nouveau `load.gd` rejoue le snapshot warehouse (72 triangles), les
positions et le trajet d'auditeur communs : rayon 10 m, hauteurs alternées
1,4/3 m, phases floor(i×60/N), auditeur rayon 0,7 m et période 240 ticks.
PCM16 original, gain -36 dB par lecteur, HRTF, occlusion, transmission,
absorption air, réflexions convolution 128 rayons, pathing désactivé,
max_simulation_sources=N, polyphonie 1 par lecteur. Échauffement 1 s,
mesure 3 s, un passage par niveau, Godot Dummy. Ce sont des screenings
avec activité concurrente du poste (navigateur/éditeur), pas des mesures
de qualification finale ni une campagne 10/30 s répétée sur deux OS.

| Sources | Événements soumis | Sources avec mix | Frames capturées | Dérive audio / réel (s) | Énergie combinée | P95 soumission (µs) | P95 dernière réflexion (ms) | Appels mix tardifs échantillonnés |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 8 | 24 | 8 | 106 496 | -0,585 | 8,30e-7 | 342 | 58,185 | 186 |
| 16 | 48 | 16 | 90 112 | -0,956 | 2,04e-6 | 412 | 85,729 | 318 |
| 32 | 96 | 32 | 77 312 | -1,246 | 8,16e-6 | 396 | 167,685 | 542 |
| 64 | 192 | 64 | 52 224 | -1,815 | 3,20e-5 | 732 | 291,619 | 3230 |
| 128 | 384 | 127 | 30 208 | -2,315 | 1,21e-4 | 1080 | 729,570 | 6859 |
| 8 / 16 rayons | 24 | 8 | 102 400 | -0,678 | 5,20e-7 | voir report | 60,013 | 181 |

**Les six essais sont invalides** : déficit d'horloge audio supérieur
à 0,4 s malgré zéro discarded frames (ce compteur ne mesure que le
buffer AudioEffectCapture). À 128 sources, erreur native explicite
`max_simulation_sources exceeded (create_source_handle)` : 127 sources
avec mix natif malgré 384 événements soumis. La réduction à 16 rayons
ne résout pas la dérive. La soumission GDScript est mesurée séparément ;
les valeurs de réflexion sont les dernières durées de passe asynchrone
échantillonnées tous les six ticks, pas des coûts agrégés par tick.

Blocs DSP natifs observés par lecteur : P95 (borne haute du bin de
l'histogramme) 640/640/512/640/640 µs ; maxima
1044/1236/1209/993/1384 µs. Ces valeurs ne mesurent pas la somme des
coûts du thread audio ni les deadlines du mix global. Les compteurs
sont récoltés avant redéclenchement et en fin de fenêtre, avec remise
à zéro entre les segments ; ils peuvent manquer des voix détruites
entre les lectures. `late_mix_count` compte les écarts entre appels
de mix, pas des frames de fallback ; le champ fallback est donc null.
Latence matérielle, VRAM et mémoire des probes indisponibles.
CPU/RSS du vrai processus non récupérés lors de la matrice v2 (lecture
Godot des pseudo-fichiers /proc de longueur nulle). La lecture directe
par ligne a corrigé ce point pour l'essai réduit : CPU 2,14 s sur
3,00 s (~71,34 % d'un cœur), RSS maximum 312 512 512 octets (~298 Mio).
Ces valeurs ne sont pas extrapolées aux cinq autres essais.

Preuves non versionnées :
`build/audio-native-qualification/nexus/load-screening-v2/{8,16,32,64,128}/`
et `load-screening-reduced-16rays/8/`, avec reports, PCM et logs.
L'essai de diagnostic v1 (8 sources, -0,748 s) est également préservé.
Chaque fichier PCM peut être vérifié indépendamment ; les rapports v2
ont une accumulation float32 (écart relatif observé inférieur à 3,3e-5),
les futures mesures accumulent en float64. Aucun critère de screening
n'a été modifié.

```sh
TOOLS=prototypes/fps-sandbox/tools/acoustics
BASE=build/audio-native-qualification/nexus/load-replay-new
mkdir -p "$BASE"
for count in 8 16 32 64 128; do
  mkdir "$BASE/$count"
  python3 "$TOOLS/nexus/capture.py" --godot "$GODOT_BIN" \
    --reference build/audio-a38-v2/captures/06-warehouse \
    --out "$BASE/$count" --sources "$count" --warmup 1 --seconds 3 \
    > "$BASE/$count.log" 2>&1
  echo "$count exit=$?"
done
python3 "$TOOLS/nexus/verify_load.py" "$BASE"/*/
# Code 2 attendu si l'intégrité est vérifiée mais le screening échoue.
```

Le contrôle réduit se reproduit dans un nouveau dossier avec
`--sources 8 --rays 16 --warmup 1 --seconds 3`. La qualification
temps réel, Windows, pathing précalculé, transition continue,
écoute casque et audit complet des licences restent ouverts.

## A3.11 — ablation contrôlée des réflexions (8, 16, 32 sources)

Les quatre profils ci-dessous isolent deux groupes de traitement :
simulation directe (occlusion, transmission, absorption de l'air) et
réflexions par source. Tous conservent le HRTF direct, la distance
inverse native, les mêmes 72 triangles du warehouse, positions, gain
-36 dB, stimulus PCM16, trajectoire et calendrier d'événements. Le
pathing et la réverbération propre à l'auditeur (`apply_reverb`,
`reverb_send`) sont explicitement désactivés dans les quatre profils ;
le bus de convolution des réflexions par source reste configuré.

| Profil | Occlusion / transmission / air | Réflexions | Rayons temps réel |
|---|---|---|---:|
| direct | non | non | 0 |
| occlusion | oui | non | 0 |
| reflections | non | oui | 128 |
| full | oui | oui | 128 |

La source upstream confirme que `reflections_enabled` pilote le flag
de simulation et le traitement DSP, et que `realtime_rays=0` coupe
le traçage temps réel. Les flags de simulation directe sont poussés
séparément dans `SourceUpdateParams` (`resonance_player_spatial.cpp`,
`resonance_server_sources.cpp`), et les coefficients de lecture
d'occlusion/transmission sont unitaires lorsque les options sont
désactivées. On ne simule donc pas la coupure en mettant seulement
le gain de réverbération à zéro. Les compteurs natifs confirment
zéro source de réflexion active et zéro passe dans les profils secs,
contre N sources de réflexion actives et des passes non nulles dans
les deux profils humides.

Un passage par combinaison, chauffe 1 s, mesure 3 s, Godot 4.7.2
Dummy, Ryzen 7 2700, traceur Default. Le navigateur et l'éditeur
étaient actifs sur le poste ; aucun autre benchmark natif n'a été
observé au démarrage. Même bibliothèque Nexus patchée que ci-dessus.

| N | Profil | Frames | Dérive (s) | Mix tardifs | Passes réflexions | P95 direct (ms) | P95 réflexions (ms) | CPU (s) | RSS (Mio) | Screening |
|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 8 | direct | 126 976 | -0,120 | 0 | 0 | 0,002 | 0 | 0,20 | 269,2 | PASS |
| 8 | occlusion | 126 976 | -0,120 | 0 | 0 | 0,427 | 0 | 0,28 | 269,3 | PASS |
| 8 | reflections | 106 496 | -0,585 | 184 | 27 | 0,002 | 63,790 | 1,94 | 298,1 | FAIL |
| 8 | full | 102 400 | -0,677 | 173 | 28 | 0,400 | 63,062 | 2,29 | 298,4 | FAIL |
| 16 | direct | 122 880 | -0,213 | 91 | 0 | 0,004 | 0 | 0,34 | 361,7 | PASS |
| 16 | occlusion | 126 976 | -0,137 | 44 | 0 | 0,776 | 0 | 0,42 | 361,7 | PASS |
| 16 | reflections | 93 184 | -0,887 | 330 | 30 | 0,004 | 83,079 | 3,27 | 419,5 | FAIL |
| 16 | full | 90 112 | -0,956 | 315 | 30 | 0,685 | 79,205 | 3,44 | 419,3 | FAIL |
| 32 | direct | 118 784 | -0,306 | 810 | 0 | 0,004 | 0 | 0,57 | 547,4 | PASS |
| 32 | occlusion | 122 880 | -0,213 | 707 | 0 | 1,676 | 0 | 0,71 | 547,1 | PASS |
| 32 | reflections | 75 776 | -1,281 | 513 | 20 | 0,004 | 153,996 | 4,44 | 663,2 | FAIL |
| 32 | full | 77 824 | -1,235 | 543 | 20 | 1,532 | 160,243 | 4,70 | 663,5 | FAIL |

Le CPU est le temps cumulé utilisateur + système du processus Godot,
sur environ trois secondes de temps réel ; il peut dépasser trois
secondes sur plusieurs threads. Le RSS est le maximum du processus
depuis son démarrage. Les P95 sont calculés à partir des 30 échantillons
de la dernière passe, pas de l'ensemble des durées individuelles.
Les mix tardifs sont les compteurs natifs récoltés comme indiqué
précédemment, pas des frames de fallback.

Les 12 cas soumettent tous les événements (24/48/96 selon N) et
observent N sources avec mix natif. Aucun discarded frame, input_dropped,
output_underrun, conv_mix_failed_blocks ou reverb_miss_blocks
échantillonné. Tous les PCM sont non nuls, non saturés et leurs
énergies sont relues indépendamment ; elles restent néanmoins très
faibles en direct (par exemple 2,569e-11 à 8 sources) par rapport au
profil reflections (8,460e-7). Aucun étalonnage de niveau ni
équivalence perceptive n'est établi par ce banc de charge.

Conclusion expérimentale : les réflexions temps réel sont le facteur
dominant du déficit d'horloge sur cette configuration. Le retrait des
réflexions suffit à respecter le seuil screening historique de 0,4 s
dans les six essais secs, même avec la simulation directe. Cependant,
les profils secs à 16/32 sources présentent encore des mix tardifs
(notamment 810/707 à 32), et le budget RSS augmente. Un PASS de ce
screening ne qualifie ni la continuité audio ni le temps réel en jeu.
L'ablation ne sépare pas les coûts du traçage de ceux de la convolution
des réflexions ; elle ne tranche pas non plus le coût d'un autre
algorithme de réverbération. Pas de modification des seuils ni du
runtime du jeu.

Reproduction (un nouveau répertoire vide par cas) :

```sh
TOOLS=prototypes/fps-sandbox/tools/acoustics
BASE=build/audio-native-qualification/nexus/ablation-new
mkdir -p "$BASE"
for count in 8 16 32; do
  for profile in direct occlusion reflections full; do
    target="$BASE/$count-$profile"
    mkdir "$target"
    python3 "$TOOLS/nexus/capture.py" --godot "$GODOT_BIN" \
      --reference build/audio-a38-v2/captures/06-warehouse \
      --out "$target" --sources "$count" --profile "$profile" \
      --warmup 1 --seconds 3 > "$target.log" 2>&1
    echo "$count-$profile exit=$?"
  done
done
python3 "$TOOLS/nexus/verify_load.py" "$BASE"/*/
```

Le vérificateur contrôle aussi les paramètres d'ablation et la
présence/absence effective des passes et sources de réflexion
natives. Code 2 attendu pour une série contenant des FAIL de
screening. Les preuves de cette campagne sont conservées sous
`build/audio-native-qualification/nexus/ablation-v1/`, 12 reports,
12 PCM, 12 logs et `status.log`.

## A3.11 — budget statique sélectif des réflexions

Campagne `selective-v1` : 16 et 32 sources, K = 0/1/2/4/8 sources
avec réflexions temps réel, toutes les autres en binaural direct +
occlusion, transmission et absorption de l'air. Ces traitements
directs restent également actifs sur les K sources réfléchies.
Même warehouse (72 triangles), cercle, trajectoire de l'auditeur,
PCM16, gain -36 dB et cadence d'événements que l'ablation précédente.
Le sous-ensemble fixe, imbriqué, est réparti uniformément :
indices `floor(slot * N / K)` pour slot de 0 à K-1.
K=0 désactive les rayons temps réel, K>0 utilise 128 rayons, traceur
Default et convolution. Pathing et réverbération propre à l'auditeur
restent désactivés. Ce n'est pas un LOD dynamique.

Exécution séquentielle, un essai par paire N/K, chauffe 1 s et mesure
3 s à 60 Hz, Godot 4.7.2 Dummy sur Ryzen 7 2700. Deux captures
indépendantes : Effects/pre-limiter (mix total) et ResonanceWet
après ResonanceAudioEffect (signal humide). Même seuil historique
de dérive absolue < 0,4 s, inchangé.

| N | K demandé/observé | Frames mix | Frames wet | Dérive (s) | Mix tardifs | Passes réflexions | P95 réflexions (ms) | P95 bus wet (ms) | CPU (s) | RSS (Mio) | Énergie wet | Screening |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 16 | 0/0 | 122880 | 122880 | -0.213369 | 88 | 0 | 0 | 0 | 0.48 | 365.7 | 0 | PASS |
| 16 | 1/1 | 118784 | 118784 | -0.306069 | 389 | 30 | 12.856 | 0.213 | 0.93 | 369.4 | 7.76156206e-8 | PASS |
| 16 | 2/2 | 118784 | 118784 | -0.306082 | 377 | 30 | 25.006 | 0.242 | 1.20 | 373.0 | 1.74820082e-7 | PASS |
| 16 | 4/4 | 110592 | 110592 | -0.491985 | 388 | 28 | 47.069 | 0.250 | 1.76 | 380.4 | 2.98095162e-7 | FAIL |
| 16 | 8/8 | 98304 | 98304 | -0.770511 | 350 | 27 | 66.390 | 0.201 | 2.31 | 394.8 | 7.30276496e-7 | FAIL |
| 32 | 0/0 | 120832 | 122880 | -0.259502 | 843 | 0 | 0 | 0 | 0.81 | 551.1 | 0 | PASS |
| 32 | 1/1 | 122880 | 122880 | -0.213319 | 695 | 30 | 12.297 | 0.130 | 1.06 | 554.5 | 7.12508946e-8 | PASS |
| 32 | 2/2 | 114688 | 114688 | -0.398905 | 814 | 30 | 23.115 | 0.150 | 1.24 | 558.1 | 1.74401270e-7 | PASS |
| 32 | 4/4 | 103424 | 103424 | -0.654352 | 745 | 30 | 41.171 | 0.177 | 2.03 | 565.6 | 3.30463132e-7 | FAIL |
| 32 | 8/8 | 98304 | 98304 | -0.770460 | 688 | 30 | 61.004 | 0.219 | 2.71 | 580.1 | 7.02650350e-7 | FAIL |

Les 30 échantillons de chaque compteur natif de sources actives de
réflexion (total et temps réel) valent exactement K dans les dix cas.
Tous les événements ont été soumis (48 ou 96) et N sources ont été
observées avec mix natif. Aucun discarded frame sur les deux bus,
ni input_dropped, output_underrun, output_blocked, reverb_miss_blocks,
conv_mix_failed_blocks ou conv_mixer_null_blocks échantillonné.
Signal wet exactement nul pour K=0, non nul/non saturé pour K>0.
Les 20 PCM ont été relus et leurs métriques vérifiées indépendamment.
Le compteur `us_reflection_apply_last` reste à zéro dans tous les cas ;
la recherche dans le source upstream ne trouve pas d'appel à son
setter hors de sa définition. Le coût DSP individuel ne peut donc pas
être déduit de ce compteur ; le temps du bus wet est observé
séparément, mais ne couvre pas toute la chaîne de convolution.

Limites : six PASS du screening ne signifient pas six qualifications
temps réel. À N=32, K=2 ne dispose que de 1,095 ms de marge ; même K=0
présente 843 mix tardifs. K=1 est la piste de budget initial à valider
par répétitions, pas une recommandation de production. Les valeurs
de dérive ne sont pas strictement monotones, la variabilité de
l'hôte et du scheduler n'est pas estimée (un essai par cas).
La sélection régulière ne couvre que les indices pairs (hauteur
1,4 m) dans cette matrice ; aucune variation de placement testée.
À N=32/K=0, les deux captures diffèrent de 2048 frames ; les
lectures de buffers ne sont pas atomiques, cause exacte non isolée.
Pas de soustraction
échantillon par échantillon ni d'estimation d'une réponse sèche
alignée. La seconde capture ajoute elle-même une instrumentation
au coût de l'essai. Aucun test de changements de budget en lecture,
de priorisation, d'hystérésis, de crossfade, de qualité perceptive,
de Windows ou de latence matérielle. Les P95 sont ceux des
échantillons de la dernière passe, non des passes individuelles.
Le compteur late_mix ne mesure pas un nombre de frames perdues.

Reproduction :

```sh
TOOLS=prototypes/fps-sandbox/tools/acoustics
BASE=build/audio-native-qualification/nexus/selective-new
mkdir -p "$BASE"
for n in 16 32; do
  for k in 0 1 2 4 8; do
    target="$BASE/$n-$k"
    mkdir "$target"
    python3 "$TOOLS/nexus/capture.py" --godot "$GODOT_BIN" \
      --reference build/audio-a38-v2/captures/06-warehouse \
      --out "$target" --sources "$n" --profile selective \
      --reflected-sources "$k" --warmup 1 --seconds 3 > "$target.log" 2>&1
    echo "$n-$k exit=$?"
  done
done
python3 "$TOOLS/nexus/verify_load.py" "$BASE"/*/
```

Preuves conservées dans
`build/audio-native-qualification/nexus/selective-v1/` :
10 rapports JSON, 10 PCM mix, 10 PCM wet, 10 logs et status.log.
Le vérificateur garde le verdict historique, contrôle les indices
sélectionnés, les pics de sources réfléchies observés et relit le
PCM wet. Exit 2 attendu pour cette série contenant quatre FAIL.

## A3.11 — budget dynamique : scénario réaliste et recouvrement transitoire

Le profil `dynamic` sélectionne les K sources qui reçoivent des réflexions
détaillées, avec hystérésis (marge 3 dB, maintien 0,5 s), fondu croisé de
0,25 s et, pour Nexus, un délai de **0,3 s** avant qu'une source libérée ne
puisse céder sa place (le backend relit la configuration d'un lecteur toutes
les 15 frames, sur sa propre phase : 18 frames couvrent ce décalage).
La référence est `reflection_budget.py` ; `reflection_budget.gd` en est le
port, vérifié frame par frame par `reflection_budget_test.gd`.

### Deux scénarios, sélectionnables par argument

| Argument | Disposition |
|---|---|
| `--scenario=agitated` (défaut) | 32 sources sur un anneau de 10 m, rayon 3–25 m, période 8 s par source, auditeur circulant ; audibilité non pondérée. Mesure historique : à K=1, environ 33 % du temps sans aucune réflexion détaillée. |
| `--scenario=realistic` | 32 sources, rayons balayés lentement (périodes 2,5–4,5 s, amplitude 2–4 m autour de 10 m), auditeur qui marche (14 s / 19 s), **pondération de gameplay** : les indices `1` et `5` de chaque bloc de 8 reçoivent une importance de 1,0 et 0,5 (soit +12 dB et +6 dB), le reste 0,05. Les sources importantes gardent donc leurs réflexions même quand une source voisine passe près. |

`--overlap=true` active le recouvrement transitoire pour les deux scénarios ;
`--overlap` n'est accepté qu'avec `--profile=dynamic`. Les valeurs par défaut
(`agitated`, `--overlap` absent ou faux) reproduisent exactement le budget strict
précédent.

### Bornes du recouvrement

- **Strict (défaut)** : jamais plus de K sources avec réflexions non nulles.
  Une source qui n'a pas encore commencé attend que la source libérée ait fini
  son fondu **et** son délai de 0,3 s ; le prix est un trou de jusqu'à 0,55 s
  sur une poignée (aucune réflexion détaillée pendant ce temps). Mesuré sur une
  passation K=1 : 65 frames avant le premier pas de fondu entrant.
- **Recouvrement** : la source sélectionnée en remplacement peut démarrer dès
  que la place est attribuée, pendant que l'ancienne finit son fondu, ce qui
  **borne la transition à K+1 sources** — jamais K+2. Mesuré sur la même
  passation : 31 frames, et les deux propriétaires coexistent exactement une
  durée de fondu (15 frames).
- **Pourquoi K+1 et pas davantage** : pendant une transition, la phase de
  rafraîchissement native (15 frames) et le fondu croisé (0,25 s) empêchent la
  configuration Nexus d'être ferme immédiatement. Autoriser deux transitions
  simultanées demanderait K+2 sources réfléchies en pointe ; le port et ses
  tests imposent donc la borne K+1.

### Le plafond est un entier fixé à la construction

Le plafond n'est plus un drapeau lu à l'exécution : c'est un entier
`enabled_ceiling` fixé à la construction (`budget` ou `budget + 1`). Une source
à poids nul ne démarre que si le nombre de sources déjà actives (montantes ou
sortantes) plus elle-même ne dépasse pas ce plafond, soit `actives < enabled_ceiling`.
La forme précédente (`challengers < budget + headroom`, avec un décrément fondé
sur les « places réservées ») ne changeait la décision que si une source
sélectionnée autre que la candidate n'était pas déjà active, un état qui
n'apparaît dans aucune trame des dispositions rejouées.
Les deux formes donnent des poids identiques sur les fenêtres rejouées (24 000
frames `agitated`/`realistic` à K=1, 2 et 4, 3 600 000 frames de 600 traces
aléatoires indépendantes en recouvrement), et la totalité de la suite
`unittest`. Le contrôle inverse (un plafond gonflé) diverge, lui, sur 7
configurations et 537 traces : le banc d'essai distingue bien une vraie
mutation. `report.json` publie le plafond (`enabled_ceiling`) et le drapeau
`overlap` qui l'a produit.

### Vérification sans audio

```sh
TOOLS=prototypes/fps-sandbox/tools/acoustics
cd "$TOOLS" && python3 -m unittest test_reflection_budget -v
# invariants, parité du sélecteur et dispositions du profil dynamic, dans un projet jetable
bash "$TOOLS/reflection_budget_check.sh" "$GODOT_BIN"
```

Le lanceur copie les sources dans un projet temporaire à la racine `res://` (les
scripts de `nexus/` préchargent leurs voisins par ce chemin), lance `--import`
(enregistrement de `class_name`), puis deux suites en headless. Il échoue si un
log contient `SCRIPT ERROR`, une ligne `FAIL` ou si la ligne de verdict (`PASS`)
manque — une ligne `print()` quelconque ne suffit donc pas.

1. `reflection_budget_test.gd` compare le port à la référence frame par frame,
   sur le flux aléatoire (K=2) et la disposition réaliste (K=1), et vérifie les
   bornes du sélecteur : décalage d'une passation stricte (65 frames), d'une
   passation en recouvrement (31 frames), fenêtre de double propriété (15
   frames, un seul fondu) et apparition des deux propriétaires d'une passation.
2. `load_scenarios_parity.gd` rejoue les dispositions de `nexus/load_scenarios.gd`
   (`agitated` et `realistic`, 1000 frames chacune, sur de vrais nœuds
   `AudioStreamPlayer3D`) contre les frames exportées par
   `reflection_budget.py layouts` : la graine, l'ordre des tirages, le trajet de
   l'auditeur et le plan de mesure doivent tous correspondre, à 1e-4 dB près
   (écart mesuré ≈ 2e-6 dB, bruit float32 des transformations de nœuds). Cette
   suite a été ajoutée parce que la disposition `realistic` divergeait de la
   référence sur les 1000 frames sans qu'aucun test ne s'en aperçoive.

Marche à suivre sans le lanceur : copier `reflection_budget.gd`,
`reflection_budget_test.gd`, `reflection_budget.py`, `load_scenarios.gd` et
`load_scenarios_parity.gd` dans un projet jetable, lancer `--import`, écrire
`_reflection_layout_frames.json` avec
`python3 reflection_budget.py layouts --ticks=1000 > _reflection_layout_frames.json`,
puis exécuter chaque suite avec
`--headless --audio-driver Dummy --path <projet> --script <suite>.gd`.

Les dispositions de sources du profil `dynamic` vivent dans
`nexus/load_scenarios.gd`, préchargé par `load.gd` : lancer un replay de charge
exige donc de copier aussi `load_scenarios.gd` à la racine du projet avec
`load.gd` et `reflection_budget.gd`.

`reflection_budget_test.gd` passe ses arguments par un fichier
`_reflection_budget_vector.py` écrit dans le projet : `OS.execute` passe par
`/bin/sh`, qui réinterpréterait la source Python passée en `-c`. Sans
`python3` disponible, le contrôle de parité et la disposition réaliste
échouent explicitement (les invariants internes restent évalués). La parité
s'appuie sur un générateur portable (`lcg`) partagé par les deux
implémentations : les intents (sélection, hystérésis, libérations) et les
poids sont comparés frame par frame.

### Vérificateur de charge

`verify_load.py` applique l'un des trois régimes suivants selon `backend_settings` :

- **Rapports conservés avant la fonction `dynamic`** (profil absent) : la
  vérification d'ablation ne s'exécute pas, ces captures restent jugées par les
  contrôles PCM, de durée et de screening.
- **Schéma courant** (présence de `scenario`, `overlap` et `enabled_ceiling`) :
  `overlap` doit être un booléen, `scenario` valoir `agitated` ou `realistic`,
  `enabled_ceiling` valoir K sans recouvrement et K+1 avec, `settle_s` rester
  au moins à 0.3 s (rafraîchissement natif des configs, 15 frames), et
  `margin_db`, `hold_s`, `fade_s` garder les valeurs par défaut du sélecteur
  (3.0 dB, 0.5 s, 0.25 s). Le pic du sélecteur (`active_peak`) et les
  échantillons natifs (`reflection_source_samples`,
  `realtime_reflection_source_samples`) sont bornés par `enabled_ceiling`, et
  chaque `*_peak` doit égaler le maximum de ses échantillons.
- **Schéma historique** (rapports de `dynamic-v1`/`dynamic-v2`, sans ces
  champs) : le chemin reste strict, borné par `reflected_budget` seul, pour que
  les preuves conservées restent vérifiables sans relâcher leur verdict.

Un rapport qui déclare `overlap: false` alors que son pic enregistré vaut K+1
est donc rejeté, et un plafond incohérent avec le drapeau l'est aussi.
