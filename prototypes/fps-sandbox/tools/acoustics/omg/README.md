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

## A3.11 — budgets réduits et initialisation GPU

Le commit source et le binaire restent identiques. `OmgWorld` expose
`quality` (-1 auto, 0 low, 1 medium, 2 high, 3 ultra), `rays`, `bounces`,
`late_rays` (0 = valeur du niveau), `diffraction`, `gpu_budget` et
`set_render_budget(-1..4)`. `effective_budget()` rapporte les paramètres
du traceur ; `stats()` expose le budget de rendu, le nombre de sources,
le dernier tick, la charge et l'état GPU. Références :
`crates/omg-godot/src/nodes.rs` (OmgWorld, sim_config, stats),
`crates/omg-audio/src/sim.rs` (LADDER) et `governor.rs` (LADDER).
Le niveau high CPU est 1024 rayons / 6 rebonds / 128 rayons tardifs ;
low est 512 / 3 / 48. Les surcharges ci-dessous réduisent ces trois
leviers à 128 / 2 / 16 tout en gardant diffraction, moteurs v6 et portals.
Le budget interne des recherches d'arêtes et connexions reste celui
du niveau low : ce réglage n'est donc pas le rung 0 de la simulation.
Rendu rung 0 : 48 taps, 4 points HRTF, 12 sources rendues et 2 sources
convoluées (rung 1 : 96 / 8 / 24 / 4). `stats.rendering` est une
observation interne, pas le nombre garanti de sources simultanément
audibles. `backend/host.rs:Host::new` fixe 20 Hz de simulation ;
`EngineConfig::default` fixe `exact_hz=120` pour les mises à jour exactes
intermédiaires. Aucun réglage GDScript de ces deux fréquences n'est exposé
à ce commit ; `update_now()` transmet l'état sans imposer un tick.

### CPU — screening allégé

Reprendre la boucle précédente avec un nouveau répertoire de sortie et
ajouter `--quality 0 --render-budget 0 --rays 128 --bounces 2 --late-rays 16 --verbose`.
Même entrepôt, PCM, gain, positions et fenêtres 1 + 3 s ; même seuil de
0,4 s, sans correction de l'horloge ni normalisation du signal. Les
rapports incluent les réglages effectifs. Hôte concurrent (loadavg 1 min
au début 2,48–2,86). Résultats bruts dans `build/audio-native-qualification/omg/load-low-r0/`.

| Sources | Événements | Trames | Écart s | Fallback trames | Énergie L+R | Tick sim moyen ms | Charge native | CPU user/sys s | RSS Mio |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 8 | 24 | 94208 | -.864 | 22528 | .000013947 | 13.59 | .632 | 5.04/.33 | 206.4 |
| 16 | 48 | 83968 | -1.096 | 21504 | .000024931 | 23.91 | .792 | 6.56/.30 | 210.6 |
| 32 | 96 | 85504 | -1.061 | 21504 | .000029740 | 32.23 | .784 | 8.46/.41 | 243.0 |
| 64 | 192 | 65536 | -1.514 | 15360 | .000027069 | 45.53 | 1.212 | 10.76/.42 | 265.4 |
| 128 | 384 | 68608 | -1.444 | 17408 | .000022356 | 45.14 | 1.313 | 11.20/.50 | 326.1 |

5/5 invalides (exit 1 : `capture_clock_differs_from_wall_time`). Tous
les événements acceptés et aucune trame rejetée par le tampon. Les
ticks échantillonnés sont moins coûteux, mais cela ne valide ni le rendu
temps réel, ni la préservation des sources audibles. En particulier, la
baisse d'énergie à 128 n'établit pas à elle seule une perte de voix
(durées audio différentes et budget réduit). Aucun essai 30 s justifié.

### GPU — disponibilité observée, screening invalide

Le manifeste `omg-godot/Cargo.toml` active le feature GPU d'omg-audio.
L'option `--compute gpu` expose uniquement les nœuds NVIDIA / DRM render
et `/sys` en lecture seule au sandbox, sans HOME réel ni réseau. La
première sonde de 8 sources, sans attente dédiée, a produit un signal
nul et aucun tick terminé (`gpu=false`, `gpu_ms=0`, `ticks=0` après la
mesure). Cela ne prouve pas une absence d'adaptateur : `threaded.rs:sim_loop`
publie ces stats seulement après un tick terminé ; `sim.rs:set_geometry`
reconstruit le walker et `omg-gpu/src/v3.rs:new_async` initialise wgpu et
quatre pipelines de calcul. La seconde sonde ajoute une attente bornée
de disponibilité, distincte de la chauffe et de la mesure :

```sh
mkdir -p "$base/gpu-replay/8"
python3 prototypes/fps-sandbox/tools/acoustics/omg/capture.py \
  --godot "$GODOT_BIN" --reference build/audio-a38-v2/captures/06-warehouse \
  --out "$base/gpu-replay/8" --sources 8 --warmup 1 --seconds 3 \
  --quality 0 --render-budget 0 --rays 128 --bounces 2 --late-rays 16 \
  --compute gpu --gpu-ready-seconds 20 --verbose
```

Le moteur a signalé `compute=gpu`, `gpu=true`, `gpu_ms=0,496` après
5,700 s d'attente et 3 ticks terminés. Fin de mesure : 82 ticks,
`gpu_ms=2,081`, tick moyen échantillonné 13,27 ms ; 24 événements acceptés,
96 256 trames, aucune trame rejetée, énergie L+R 0,0000139403,
27 392 trames de fallback, dérive -0,817 s (exit 1). RSS processus
556,3 Mio ; CPU user/sys 9,96/1,52 s et wall 10,83 s avec startup.
La sortie contient aussi un panic khronos-egl 6.0.0, lib.rs:841,
`Option::unwrap()` sur None, à l'arrêt. Le statut GPU signifie qu'un
walker wgpu a été créé et a terminé une marche ; il ne donne ni nom,
type ou backend de l'adaptateur (GPU physique vs logiciel non établi),
ni VRAM ou occupation GPU. Le code sélectionne `HighPerformance` via
wgpu, mais ne publie pas `adapter.get_info()` à Godot. Le cap natif
de 64 sources tracées par tick reste distinct des sources enregistrées.
Pas de matrice GPU étendue ni de qualification temps réel. Logs, PCM,
report.json et process.time dans `gpu-readiness/8` et `gpu-readiness-v2/8`.

### Asymétrie HRTF et durée de vie du lecteur

Les captures champ libre ont un fond exactement nul ; dans les 512
trames à partir du premier échantillon dépassant 1e-6, les ILD sont déjà
les mêmes qu'en intégrant toute la réponse (+5,272 dB face, +16,104 à
gauche, -12,787 à droite, -2,973 dos, +4,770 dessus, +3,436 dessous).
Une nouvelle capture face après correction de l'arrêt reproduit
5,27154 dB. La dissymétrie est donc reproductible sur l'impulsion directe,
et non imputable à une queue de réverbération. Dans le fichier épinglé
`hrir_grid.bin` (1819 directions × 128 taps, parser `omg-dsp/src/hrtf.rs`),
les filtres aux directions locales médianes (+X face, -X dos, ±Z) ont
une énergie gauche/droite identique (ILD 0 dB). Les directions ±Y
ont des ILD miroir ±17,548 dB. `nodes.rs:sync_listener` convertit le
repère Godot en Z-up, calcule le yaw à partir du vecteur avant ;
`omg-dsp/src/ambi.rs:HeadRotation` tourne le champ vers le repère tête.
Les sources utilisent aussi un décodeur SH et le mixeur interne ;
la cause exacte du biais n'est pas isolée. Ne pas corriger le PCM ni
attribuer le problème au seul jeu de données HRIR sans sonde DSP isolée.

La sonde `--lifecycle <cas> --verbose` permet de distinguer cinq cas
dans le même sandbox : `idle`, `bus`, `world-offline`, `world-realtime`,
`world-stop`. Les cinq quittent avec 0 ; seul `world-realtime` produit
le warning `1 ObjectDB instance was leaked at exit`, identifiant
anonyme et `Orphan StringName: Effects`. Le contrôle `world-stop` arrête
explicitement l'AudioStreamPlayer, met son stream à null, attend 0,1 s,
libère le monde, retire le bus et attend encore 0,1 s. Le warning disparaît.
`shutdown.gd` applique cette séquence après l'écriture des mesures,
sans modifier les fenêtres de capture. Nouvelle validation :
`shutdown-validation/world-stop.log` et `front.log`, exit 0 sans warning ;
capture front 131072 trames, peak 0,0101047, zéro rejet. Les logs des
contrôles sont dans `lifecycle/`. Cela corrige la fermeture de notre
sonde CPU, pas une preuve d'absence de fuite native en jeu ni de résolution
du panic EGL observé en GPU avant ce correctif.

## A3.11 — ablation CPU contrôlée à 8 sources

Le commit source, le binaire, l'entrepôt, la géométrie, les positions,
le PCM, le gain et les fenêtres 1 + 3 s sont identiques aux screenings
précédents. Sept exécutions séquentielles, une par configuration ;
hôte non isolé (loadavg 1 min au lancement 2,21–4,22). Aucun changement
de seuil ni remplacement du signal par un proxy. Les sondes Nexus
étaient terminées au lancement de la campagne OMG ; la charge des
applications interactives n'était pas contrôlée.

```sh
mkdir -p "$base/ablation-replay"
python3 prototypes/fps-sandbox/tools/acoustics/omg/ablation.py \
  --godot "$GODOT_BIN" --reference build/audio-a38-v2/captures/06-warehouse \
  --out "$base/ablation-replay"
```

Le runner conserve le code de sortie et la commande de chaque cas dans
`campaign.json`, poursuit même si un cas échoue et renvoie 1 si au
moins un cas échoue. Chaque cas active `--native-record` : WAV stéréo
float32 et CSV natifs en plus de la capture Godot. Le CSV mesure la
durée de `OutputReader.read` (copie du ring, attente du verrou,
calcul fallback) depuis `OmgOutputPlayback::mix`, non le DSP isolé
ni l'ensemble du callback Godot. Le WAV et son CSV sont validés par
taille, format, nombre de trames et finitude ; aucun rééchantillonnage.
Leur début/fin n'est pas synchronisé au tampon Godot au niveau échantillon
(un bloc de 512 trames de plus dans `full-r1`, aucun écart de nombre
dans les six autres cas). `simulation_tick_observations` conserve les
statistiques natives quand le compteur de ticks avance, sans répéter
intentionnellement les mêmes ticks ; les champs atomiques ne constituent
pas une capture synchronisée et des ticks peuvent être manqués.

### Interrupteurs réellement disponibles

- `full-r1` : v6.6, qualité high, rendu rung 1 ; `full-r0` change
  seulement le budget de rendu. `reduced-r0` utilise low, 128 rayons,
  2 rebonds et 16 rayons tardifs de base, rendu rung 0.
- `--engine-version v65` désactive v6.6 (`engine_v66=false`). Dans
  `omg-audio/src/sim.rs`, `LATE_FACTOR_V66=8` multiplie les rayons
  tardifs lorsque v6.6 est actif. Le budget de base de 16 devient
  donc 128 en v6.6, contre 16 en v6.5 ; high 128 devient 1024.
  `effective_budget()` rapporte la base, avant ce facteur. Ce changement
  réactive aussi le limiteur de montée du champ aléatoire v6.4 : ce
  n'est pas une ablation des seuls rayons tardifs.
- `--no-diffraction` désactive les recherches de diffraction, mais
  conserve le direct, les réflexions et la réverbération. La combinaison
  v6.5 + diffraction désactivée reste un moteur de propagation complet.
- `--engine-version v3` désactive v4/v5/v6 et leurs extensions ; v3
  conserve réflexions précoces et réverbération paramétrique. Ce n'est
  pas un mode direct seul. `--no-portals` est aussi exposé, mais non testé
  isolément ici : la fixture ne contient pas d'aperture dynamique OmgDoor.
- Aucun mode direct seul, mute des taps/FDN, ni réglage de la cadence
  native 20/120 Hz n'est exposé par `OmgWorld`. Les surcharges de budget
  à zéro signifient « défaut du niveau », pas « désactivé ». Le rendu
  synchrone hors ligne ne représente pas ce workload en temps réel.
  Une ablation de ces fonctions nécessiterait une instrumentation du
  code Rust natif ; le source épinglé reste inchangé dans cette campagne.

### Résultats observés

| Cas | Ticks terminés | Tick moyen / P95 ms | Trace tardive moyenne ms | Trames | Dérive s | Fallback trames | Énergie L+R |
|---|---:|---:|---:|---:|---:|---:|---:|
| full-r1 | 54 | 54,55 / 65,14 | 37,76 | 101376 | -0,701 | 25088 | 0,000015522 |
| full-r0 | 56 | 50,88 / 60,39 | 36,40 | 106496 | -0,585 | 25600 | 0,000014472 |
| reduced-r0 | 60 | 15,83 / 18,27 | 8,13 | 93696 | -0,875 | 22016 | 0,000013765 |
| reduced-v65-r0 | 60 | 8,75 / 10,92 | 1,18 | 98304 | -0,770 | 24064 | 0,000014216 |
| reduced-no-diffraction-r0 | 59 | 14,45 / 17,89 | 6,75 | 102400 | -0,678 | 24576 | 0,000011532 |
| reduced-v65-no-diffraction-r0 | 59 | 8,06 / 10,67 | 1,03 | 98304 | -0,770 | 24064 | 0,000011097 |
| reduced-v3-r0 | 60 | 15,82 / 20,86 | 1,10 | 96256 | -0,817 | 24064 | 0,000004974 |

| Cas | Callbacks natifs | Take P95 / max ms | Takes ≥ bloc nominal | CPU user/sys s | RSS Mio |
|---|---:|---:|---:|---:|---:|
| full-r1 | 199 | 16,704 / 30,346 | 18 | 11,96 / 0,41 | 228,1 |
| full-r0 | 208 | 10,846 / 26,958 | 10 | 11,76 / 0,42 | 228,0 |
| reduced-r0 | 183 | 23,304 / 29,517 | 22 | 5,09 / 0,33 | 206,8 |
| reduced-v65-r0 | 192 | 21,416 / 27,786 | 19 | 3,55 / 0,41 | 225,1 |
| reduced-no-diffraction-r0 | 200 | 20,143 / 28,668 | 16 | 4,59 / 0,37 | 207,1 |
| reduced-v65-no-diffraction-r0 | 192 | 21,668 / 29,266 | 21 | 3,14 / 0,34 | 200,8 |
| reduced-v3-r0 | 188 | 22,948 / 32,207 | 19 | 4,63 / 0,32 | 207,2 |

Les sept cas acceptent 24/24 événements, produisent un signal réel
et ne rejettent aucune trame dans le tampon de capture ou le recorder.
Le PCM brut est fini et sa taille correspond au nombre de trames déclaré.
Les sept WAV/CSV passent la validation structurelle ; le compteur late
du CSV égale celui du rapport de capture. Aucun warning ObjectDB observé
sur ces sept arrêts CPU. Les sept captures restent invalides (exit 1 :
`capture_clock_differs_from_wall_time`). Un bloc de 512 trames à 44,1 kHz
représente 11,61 ms ; dépasser sa durée nominale est un indice de coût,
pas une preuve de dropout physique avec le driver Dummy. Les budgets
réduits et v6.5 réduisent les temps de simulation observés, notamment
la marche tardive, mais ne résolvent pas le coût de récupération audio
ni la dérive. La charge et les différences de signal empêchent une
conclusion causale fine ou un classement de fidélité ; aucune mesure
de latence matérielle, qualité perceptive ou stabilité production.
Preuves : `build/audio-native-qualification/omg/ablation-v1/`.

## A3.11 — diagnostic hors ligne du lecteur natif

Analyse des sept CSV natifs d'`ablation-v1`, sans nouveau rendu,
compilation ni modification du source épinglé. Reproduction :

```sh
python3 prototypes/fps-sandbox/tools/acoustics/omg/analyze_callbacks.py \
  build/audio-native-qualification/omg/ablation-v1
```

### Chemin de lecture et limites des compteurs

Dans `crates/omg-godot/src/backend/host.rs` (commit épinglé),
`Host::start_output` produit des blocs de 256 trames. Le producteur
vérifie la place dans le `Mutex<VecDeque>`, prend le mutex `out`,
exécute `Out::render`, puis pousse le bloc dans le ring **avant de
relâcher `out`**. Quand le ring est plein, il dort 1,5 ms. Le lecteur
`OutputReader::read` vide d'abord le ring ; si le bloc demandé n'est
pas complet, il attend le mutex `out`, vide de nouveau le ring et
calcule lui-même les seules trames encore manquantes. Le compteur
`late` n'augmente que pour ce dernier calcul : une lecture peut attendre
longtemps le producteur puis trouver le ring rempli, avec `late=0`.
Le mutex du ring est relâché avant de prendre `out` côté lecteur ;
aucune inversion de ces deux verrous n'est identifiée dans ce chemin.

`stats.ring` rapporte `ring_target`, pas le remplissage instantané.
`read_max` fait croître cette cible jusqu'à trois fois le plus grand
callback, arrondi à 256. Dans les sept cas : callback 512 trames,
cible 1536 (34,83 ms à 44,1 kHz). Le volume de calcul de secours ne
mesure ni le nombre de lectures ayant attendu un verrou, ni les silences,
ni les pertes de trames au périphérique.

`nodes.rs:OmgOutputPlayback::mix_rawptr` mesure la durée autour de
`r.read()` ; le temps exclut le remplissage initial du scratch, la copie
finale vers Godot, `record::push` et `flight::push`. `record.rs` relève
`at_ms` au début de `push` (donc après `read`), avant de copier le PCM
dans le ring du recorder. Ce sont des horodatages proches de la fin de
lecture et non des débuts de callbacks matériels. Les CSV n'isolent ni
le temps d'attente de `out`, ni celui du ring, ni le DSP pur. Le compteur
`load` du governor mesure `Out::render` de part et d'autre du DSP et
inclut commandes, application de frame, statistiques et mesures de niveau,
mais pas l'attente de `out` ou l'insertion du producteur dans le ring.
`omg-audio/src/threaded.rs:AudioOut::render` appelle `Mixer::apply`
quand une nouvelle frame arrive ; le contrat de `mixer.rs` reconnaît de
petites allocations sur ce chemin, contrairement à `Mixer::render` seul.
Le calcul et la publication des résumés de frame se font aussi sous
`out`. Ce sont des coûts potentiels, pas des durées déjà isolées.

### Observations reproductibles

Sur 1362 lectures, 1031 n'ont aucun fallback, 331 calculent la totalité
du bloc de 512 trames en secours, aucune n'est partielle. 125 lectures
dépassent la durée nominale 512/44100 = 11,61 ms ; 122 d'entre elles
(97,6 %) ont `late=0`. Pour `reduced-v65-r0`, P95 des lectures sans
fallback 22,734 ms, P95 avec fallback complet 9,259 ms ; les 19 lectures
au-delà de 11,61 ms n'ont aucune trame tardive comptabilisée.

Un découpage descriptif aux intervalles entre horodatages >50 ms
(choisi après inspection, sans changement du seuil de validation)
isole 168 groupes complets de huit lectures. 153/168 (91,1 %) suivent
le motif `RRRFRRRF` (`R` = aucune trame calculée en secours, `F` =
fallback complet ; R ne signifie pas absence d'attente). Les trois
premières lectures ont chacune une médiane de 1 µs, la quatrième
6,354 ms, la cinquième 14,838 ms, les sixième et septième 1 µs, la
huitième 6,154 ms. La cinquième lecture dépasse la durée nominale
dans 102/168 groupes complets. Par cas, médiane entre la dernière fin
d'un groupe et la première fin du suivant : 92,984–93,016 ms ; médiane
entre premières fins de groupes successifs : 113,301–131,096 ms.
Le motif est cohérent avec une demande en rafale de 4096 trames
(92,88 ms à 44,1 kHz) contre une cible de 1536, suivie d'un délai
proche de 93 ms. Il suggère un rythme du pilote Dummy dépendant de
la durée du rendu, mais le code du pilote Godot correspondant au
binaire n'a pas été vérifié localement : le mécanisme de sommeil exact
reste une hypothèse. Les dérives observées restent invalides au seuil
initial ; elles ne suffisent pas à établir des dropouts matériels.

### Hypothèses et expériences futures (non exécutées)

La lecture 5 longue après un fallback en lecture 4, puis les lectures
6 et 7 rapides, est compatible avec un producteur qui reprend le
verrou `out` et remplit le ring avant de laisser avancer le lecteur.
La succession des blocs et l'exclusion mutuelle sont établies par
le code ; la durée de verrouillage, la réacquisition du mutex et la
préemption des threads ne sont pas observées séparément. La présence
de callbacks longs sans fallback exclut l'interprétation de `late`
comme compteur exhaustif de dépassements de délai.

1. Contrôle du pilote : même Godot et même taux avec une source PCM
   préallouée à coût minimal, puis OMG inchangé, enregistrer les débuts
   et fins de callbacks ainsi que le cycle complet du pilote si le
   source correspondant devient disponible. Ne pas déduire une latence
   matérielle du driver Dummy.
2. Variante diagnostique du source épinglé, isolée du source de
   référence, à activer explicitement : timestamps monotones au début
   et à la fin de chaque acquisition des verrous ring et `out`, nombre
   de trames dans le ring avant/après les deux drains, nombre de trames
   réellement calculées en fallback, durée de ce rendu ; côté producteur,
   attente de `out`, durée de rendu de 256 trames, durée et remplissage
   avant/après push, sommeil. Séparer aussi application de frame,
   rendu mixer et télémétrie dans `Out::render`. Stocker des enregistrements
   de taille fixe dans des buffers préalloués par thread ; aucun log,
   verrou additionnel, I/O ou allocation dans le callback. Comptabiliser
   les pertes du traceur, vérifier les bilans de trames. Comparer variante
   inactive/active au même binaire pour borner le coût de mesure.
3. Après libération du CPU, essai A/B/A du même workload avec cible
   1536 vs 4096 puis éventuellement 8192, sans changer l'ordre des
   verrous ni la politique de fallback. La capacité supérieure est
   uniquement une sonde : 4096/8192 trames représentent 92,88/185,76 ms
   d'avance maximale théorique et peuvent augmenter le retard sonore.
   Enregistrer l'occupation réelle, le temps de rendu, le débit et les
   délais ; aucun choix de production sur cette expérience seule.
4. Si les attentes de `out` dominent après contrôle du pilote, étudier
   un modèle à producteur unique, ring SPSC préalloué et lecteur borné
   sans calcul ni attente dans le callback. Ne pas simplement supprimer
   le fallback ou inverser les mutex : il faut une politique explicite
   de sous-alimentation et de reprise, et préserver l'horloge du mixeur.
   Tester l'ordre des trames, les commandes, les transitions, la latence
   et la stabilité avec le périphérique réel avant toute décision.

Le script d'analyse ne modifie aucun enregistrement. Aucune variante
native n'a été appliquée ni compilée dans ce lot ; aucun benchmark
concurrent avec Nexus.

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
propagation/HRTF réels. Configurations CPU haute et allégée testées non viables en
temps réel sur l'entrepôt à 8–128 sources dans ces conditions ; le GPU
initialisé échoue également à 8 sources. Pas de sélection définitive de
moteur, validation Windows, qualification GPU complète,
transition continue ou qualification production.
