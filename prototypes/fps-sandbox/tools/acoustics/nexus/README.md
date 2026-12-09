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
