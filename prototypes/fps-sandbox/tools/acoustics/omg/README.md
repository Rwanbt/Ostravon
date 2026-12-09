# Qualification OMG Audio — A3.10 (#49)

Source : https://github.com/JustGoscha/omg-audio/tree/4f8ff13e48fb9e96a59b0b1a607b9d33ac01a869.
Linux x86_64, Ryzen 7 2700, Rust/Cargo 1.95.0, Godot 4.7.2.
Claim confirmé : https://github.com/Rwanbt/Ostravon/issues/49#issuecomment-7537084794.
Aucune intégration au jeu ; PR #46 préservée.

## Reproduction

Depuis la racine du dépôt, avec Git, Rust, GCC, Bubblewrap et GNU time :

```sh
bash prototypes/fps-sandbox/tools/acoustics/omg/build_linux.sh
```

Le script clone au commit exact, télécharge les dépendances verrouillées
dans un Cargo home isolé puis compile hors réseau dans Bubblewrap avec
`cargo build --offline --locked --release -p omg-godot -j 3`.
Le premier essai échouait car /etc/alternatives/cc manquait dans le sandbox ;
le montage en lecture seule de /etc/alternatives corrige cette erreur.
Build réussi en 3m13s, bibliothèque 17 Mo. SHA-256 observés :
- Cargo.lock : 4a270ff9252210ad70da03f37cc83b94c7747fa4d1d8cb48c82aed9801fdb103
- libomg_godot.so : 4adb869640142825cf670f6a3969b2a1efa9c119325b5d4ea4aa6fed03022f30

Windows non compilé : target Rust Windows et MinGW absents. Aucune
compatibilité Windows démontrée.

Pour une capture avec une fixture existante du laboratoire (répertoires
de sortie vides, GODOT_BIN = chemin absolu du binaire natif) :

```sh
base=build/audio-native-qualification/omg
mkdir -p "$base/replay-front"
python3 prototypes/fps-sandbox/tools/acoustics/omg/capture.py \
  --godot "$GODOT_BIN" --reference build/audio-a38-v2/captures/00-field-front \
  --out "$base/replay-front"
```

Pour la charge commune :

```sh
mkdir -p "$base/load-replay"
for count in 8 16 32 64 128; do
  mkdir "$base/load-replay/$count"
  python3 prototypes/fps-sandbox/tools/acoustics/omg/capture.py \
    --godot "$GODOT_BIN" --reference build/audio-a38-v2/captures/06-warehouse \
    --out "$base/load-replay/$count" --sources "$count" --warmup 1 --seconds 3 \
    > "$base/load-replay/$count.log" 2>&1
  echo "$count exit=$?"
done
```

Les échecs sont conservés. Le pilote crée un projet Godot éphémère, sans
accès au réseau ni au HOME réel, copie seulement le binaire et le script.
Le mode charge utilise les mêmes positions circulaires (10 m, y alterné
1,4/3), phases floor(i*60/N), mouvement du listener (rayon 0,7 m,
période 240 ticks) et impulsion brute PCM16 4096 à 50 ms, durée 120 ms.
Le gain d'événement -36 dB est appliqué en linéaire à la source OMG
90 dB SPL à 1 m. Ce n'est pas une calibration absolue avec A3.
`add_clip` stocke les échantillons sans normalisation (backend/clips.rs).
CPU, qualité 2, budget de rendu 1 (24 voix), adaptation de l'oreille
désactivée, HRTF intégrée. Le limiteur interne OMG reste actif ; capture
Effects avant limiteur Godot mais après limiteur OMG. Les modes A3 isolés
ne sont pas reproduits individuellement. Les boîtes sont converties en
triangles orientés avec leur matériau natif ; les snapshots de portes
ne démontrent pas la mise à jour dynamique continue.

## Preuves de capture initiales

13 exécutions Godot Dummy réussies, sortie réelle stéréo, sans trames
rejetées par AudioEffectCapture. Les premiers fichiers JSON avaient
des nombres entiers sérialisés en flottants par Godot ; le pilote
corrige le schéma pour les captures suivantes. Ces valeurs sont des
mesures brutes de fumée, pas une campagne validée par l'analyseur commun.

| Cas | Peak | Énergie L+R | ILD gauche/droite dB |
|---|---:|---:|---:|
| Face | .010105 | .000180627 | +5.27 |
| Gauche | .016174 | .000336772 | +16.10 |
| Droite | .013773 | .000257994 | -12.79 |
| Dos | .005520 | .000072324 | -2.97 |
| Au-dessus | .007169 | .000088846 | +4.77 |
| En-dessous | .006348 | .000101983 | +3.44 |
| Angle | .001040 | .000013029 | +1.35 |
| Porte fermée | .000460 | .000000613 | -4.98 |
| Porte ouverte | .000447 | .000001636 | -7.17 |
| Salle fermée | .035121 | .033353468 | -.24 |
| Salle ouverte | .035121 | .015857149 | -2.18 |
| Obstacle tourné | .025742 | .032039376 | -.05 |
| Couloir L | .028521 | .048501411 | +.28 |

Le signe de l'ILD gauche/droite est cohérent, mais l'asymétrie face
(+5,27 dB) mérite investigation. L'ouverture de porte augmente l'énergie
capturée de 2,67x ; ce n'est pas une mesure de transition en mouvement.
Pas de validation perceptive ou de latence matérielle.
Logs et PCM dans build/audio-native-qualification/omg/captures/.
Godot signale un objet non libéré à la fermeture de chaque essai.

## Charge — screening réel (deux campagnes)

Entrepôt, 44,1 kHz, Dummy, 1 s de chauffe et 3 s de mesure à 60 Hz.
Machine en charge concurrente, non isolée. La seconde campagne corrige
GNU time : la mesure doit être à l'intérieur de Bubblewrap, sinon elle
mesure le lanceur (première campagne : 0 CPU, ~2 Mio RSS, invalide).
Toutes les mesures audio échouent au seuil commun de 0,4 s d'écart
entre horloge audio et temps mural. Toutes les impulsions sont acceptées
par l'API, sans garantie que toutes les voix sont rendues (budget 24).

| Sources | Événements | Trames | Écart s | Fallback trames | Énergie L+R | Tick sim moyen ms | Charge native | CPU user/sys s | RSS Mio |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 8 | 24 | 100864 | -.713 | 24320 | .000015480 | 52.00 | .506 | 12.47/.40 | 228.6 |
| 16 | 48 | 93696 | -.875 | 23296 | .000029044 | 76.70 | .662 | 12.60/.39 | 285.9 |
| 32 | 96 | 81408 | -1.154 | 22016 | .000053913 | 128.82 | .940 | 13.17/.47 | 326.5 |
| 64 | 192 | 69632 | -1.421 | 17408 | .000070241 | 291.77 | 1.189 | 13.85/.57 | 414.1 |
| 128 | 384 | 63488 | -1.560 | 15360 | .000078765 | 304.36 | 1.384 | 14.18/.68 | 462.7 |

Tous les cinq exit=1, cause capture_clock_differs_from_wall_time.
Aucune trame rejetée par le tampon de capture. Le compteur late compte
les trames que le callback calcule lui-même lorsque le ring est court
(backend/host.rs OutputReader::read), pas des trames silencieuses/perdues.
La charge native et le temps de tick sont des valeurs échantillonnées
de stats(), susceptibles de répéter la dernière valeur ; pas une
instrumentation indépendante des threads. GNU time mesure le processus
Godot complet, startup/chauffe/mesure/arrêt. Aucun DSP isolé, VRAM ou
latence matérielle mesurés. Loadavg 1 min début de cas 2,95–3,76.
Les résultats de la première campagne sont cohérents (écarts -.771,
-1.003, -1.189, -1.433, -1.584 s ; ticks 57.3, 89.2, 120.1, 258.0, 270.0 ms).
Preuves locales : build/audio-native-qualification/omg/load-screening{,-v2}/
avec logs, report.json, process.time et PCM. Pas de résultat de 30 s
valide : screening échoué, inutile de prétendre qualifier le temps réel.
Essayer ensuite GPU et budgets réduits, sur hôte au repos, avant décision.

## Licences

Racine Apache-2.0 ; omg-core, omg-dsp, omg-godot déclarent Apache-2.0 ;
omg-gpu n'a pas de champ licence dans son manifeste, couvert a priori
par la licence racine (à confirmer avant distribution).
HRIR : crates/omg-audio/hrir/NOTICE.md attribue SADIE II, sujet D2 KEMAR,
Université de York copyright 2018, Apache-2.0. Modifications documentées
dans la notice (minimum phase, ITD restauré, troncature 128 taps etc.).
README mentionne l'ancien MIT KEMAR : divergence documentaire.
Conserver attribution, notice, licence et indication des modifications.
Base : https://www.york.ac.uk/sadie-project/database.html ; DOI
10.3390/app8112029.

Audit des champs licence des 106 manifests téléchargés pour le workspace
Linux (sur-ensemble du graphe lié) : 17 MPL-2.0 (familles Godot Rust
0.5.4/gdextension-api 0.5.1 et Symphonia 0.6.1), autres MIT, Apache-2.0,
BSD-2-Clause, ISC, Zlib, Unlicense et Unicode-3.0 (unicode-ident).
MPL est copyleft au niveau fichier : respecter accès au source couvert
lors d'une distribution et préserver notices ; pas de conclusion que
la totalité du jeu devrait devenir MPL. Inventaire de redistribution
exact par cible et textes des licences à établir avant livraison.
Pas de ressources audio de la démo importées ni distribuées ici.

**Verdict provisoire :** extension Linux fonctionnelle et indices de
propagation/HRTF réels. Configuration CPU haute testée non viable en
temps réel sur l'entrepôt à 8–128 sources dans ces conditions.
Pas de sélection définitive de moteur, validation Windows, GPU,
transition continue ou qualification production.
