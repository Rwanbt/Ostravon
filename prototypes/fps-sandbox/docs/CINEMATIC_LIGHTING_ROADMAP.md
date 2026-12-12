# Éclairage cinématographique — Ostravon

## Sources et frontières

REA-Game, révision lue `d2bfaa37fe1454996c1d439d14b4f719e33a167a` :
- `research/systems/rendering/rendering-and-atmosphere.md` : synthèse comparative, notamment sections 2–9 et claims RND-002 à RND-008.
- `games/death-stranding-2/analysis/09-rendering-lighting-materials.md` et `10-world-map-and-climate.md` : identifiants observés de systèmes atmosphériques, d'éclairage et de climat, pas leurs algorithmes ni valeurs. Autorité d'acquisition non résolue ; candidats DS2-T-* restent bloqués par le dossier `ostravon/originality-boundaries.md`.
- `games/bodycam/analysis/11-lighting-and-atmosphere.md` : séparation lumière, atmosphère et décor par carte.
- `games/delta-force/analysis/19-rendering-lighting-audio.md` : combinaisons d'heure et transitions, paramètres par zone.
- `docs/ostravon-transfer.md` : indépendance du code, des assets et des paramètres.

Références publiques indépendantes :
- Guerrilla, [Nubis: Authoring Real-Time Volumetric Cloudscapes](https://www.guerrilla-games.com/read/nubis-authoring-real-time-volumetric-cloudscapes-with-the-decima-engine).
- Guerrilla, [Nubis Cubed](https://www.guerrilla-games.com/read/nubis-cubed).
- Godot, [Environment and post-processing](https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html), [Physical light and camera units](https://docs.godotengine.org/en/stable/tutorials/3d/physical_light_and_camera_units.html), [Volumetric fog and fog volumes](https://docs.godotengine.org/en/stable/tutorials/3d/volumetric_fog.html).

La documentation REA-Game renseigne des architectures et des hypothèses, pas les réglages artistiques de Death Stranding. Aucun code, shader, asset ou chiffre propriétaire n'est réutilisé. Le prototype repose uniquement sur des API publiques de Godot et des choix artistiques originaux.

## Architecture et priorités

| Phase | Objectif | Critère de validation |
|---|---|---|
| C1 | Directeur indépendant, presets et transitions, ciel physique, AgX, exposition par zone | réalisé en prototype local : trois profils, six trajets, restauration du monde |
| C2 | Grand paysage original, profondeur atmosphérique, volumes de brume placés | comparaisons proche/lointain, transition intérieure/extérieure, absence de clipping évident |
| C3 | Nuages cohérents avec soleil et météo, ombres de nuages | continuité temporelle, budget GPU par qualité, aucune texture propriétaire |
| C4 | Transport indirect, réflexions, lumière intérieure et ombres | isoler chaque technique et mesurer coût, stabilité, fuites et lisibilité |
| C5 | Exposition mesurée, HDR/SDR, étalonnage original | références gris neutre, hautes lumières préservées, absence de pompage ; paramètres de confort FPS |
| C6 | Couplage climat/matières, cycle de journée et météo régionale | état répliqué déterministe, transitions continues, humidité et séchage mesurés |
| C7 | Qualités desktop/mobile, optimisation et validation artistique | captures de jeu représentatives, GPU p50/p95/p99, test sur appareils réels |

Pas de reproduction du tone mapper propriétaire, de DDGI/LHA Decima ou de chaîne post-process tierce. Préférer les composants Godot existants tant que leur qualité et leur coût répondent au besoin. Pas de DOF, grain, vignette ou flou imposé au FPS. Un rendu cinématographique doit d'abord résulter de la lumière, du contraste spatial, des matières et de la composition.

## C1 — livraison locale

`systems/lighting/` contient le directeur, les trois profils, le gestionnaire d'atmosphère et le calcul des zones. Ciel Rayleigh/Mie natif, AgX, brouillard exponentiel distance/hauteur et perspective aérienne, brouillard volumétrique Forward+ optionnel, dégradation non volumétrique pour le backend mobile (non testée sur appareil). Transitions de 2,5 s, réévaluation de ciel limitée à 10 Hz. Exposition locale spatiale lissée, pas de mesure automatique de luminance. Le champ wetness reste déclaratif ; pas encore de liaison aux matériaux. Les zones ne créent pas encore de volumes physiques de brume.

Lancement depuis `prototypes/fps-sandbox` :
```sh
godot --path .godot/material-compressed-review/game-runtime-linux-p5 res://labs/material_lab/industrial_playable.tscn
```
F10 : clair → couvert → fin de journée → retour Art V2. F6/F8/F9 quittent le profil cinématographique pour garder les modes indépendants. F7 : ATH. Art V2 demeure le défaut en attendant qualification artistique.

RTX3060, Forward+, 1280×720 : 88 contrôles ciblés, 177 ticks de déplacement, six trajets et sept captures FPS. Zone sous couverture +0,449 EV, retour extérieur +0,005 EV, restauration de l'environnement validée. Benchmark séparé, 480 images par cas : Art V2 p50/p95 GPU 2,193/2,367 ms ; couvert C1 2,551/2,834 ms. Le coût des transitions actives n'est pas mesuré par ce benchmark. Pas de benchmark du jeu complet, de photométrie réelle ou de qualification mobile. Le sas reste un prototype, le ciel couvert encore trop plat ; un panorama original et une scène plus riche sont indispensables pour juger l'atmosphère à grande distance.

Rapport : `docs/material-evidence/industrial-cinematic-v1-rtx3060.json`. Captures locales : `.godot/material-compressed-review/game-runtime-linux-p5/.godot/industrial-playable-cinematic-first/` (outside.jpg, inside.jpg et PNG originaux).
