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

## C2 — Panorama extérieur et brumes locales

Prototype local original de 1,6 × 1,6 km, relief total 169,77 m, 41 401 sommets et 82 400 triangles. Grilles imbriquées à pas 1/2/4/8/16 m, transitions cousues par indices partagés ; pas de streaming ni LOD dynamique. Terrain physique central 100 × 100 m, limite de revue ±48 m ; sas Art V2 et vrai contrôleur FPS réutilisés, 426 rochers et 10 853 touffes statiques. Quatre familles PBR importées et vérifiées via manifeste existant. Les détails de végétation et rochers n'ont pas de collisions. Deuxième version : reliefs intermédiaires, teintes minérales/vertes et répartition de végétation améliorés ; pas de nouvelle source.

Profil extérieur indépendant : ciel physique plus lumineux, diffusion Rayleigh/Mie ajustée, brouillard distant à densité réduite par rapport au sas, longueur volumétrique 240 m. Trois volumes ellipsoïdes natifs avec densités bornées, centrés z -55/-115/-180 m, alignés sur le terrain. F10 cycle les ambiances, F11 désactive/réactive uniquement les volumes locaux. Pas de nuages, météo dynamique ou densité volumétrique interpolée. Paramètres artistiques originaux, non mesurés.

RTX3060 Forward+, 1280×720 : trois trajets FPS, 909 ticks, 7 captures vérifiées ; retour du profil lumineux validé. 143 contrôles ciblés (14 terrain dont cartes importées, 28 atmosphère, 34 zones, 8 presets, 22 directeur, 37 fog). A/B/A brume : 1,69 % des pixels avec écart maximal canal >2/255, retour activé aucun pixel >2/255 ; effet discret. Rotation caméra 240 images/état, GPU p50/p95 : volumes désactivés 5,550/5,962 ms, activés 5,338/6,435 ms. Pas de conclusion causale sur la médiane (variabilité, pas de répétitions). Pas de benchmark complet ni mobile. Essais intermédiaires avec avertissement de cache shader et menu pause après perte de focus ; dernier essai sans erreur, pause retirée uniquement du test. Le paysage est encore trop simple, ciel sans nuages, premier plan répétitif. C2 prototype réalisé, pas de validation artistique définitive. Suite C3 : couverture nuageuse, cohérence lumière du ciel et ombres au sol, puis profil de relief/éclairage plus convaincant.

```sh
godot --path .godot/material-compressed-review/game-runtime-linux-p5 res://labs/material_lab/cinematic_landscape_playable.tscn
```

Rapport `docs/material-evidence/cinematic-landscape-c2-rtx3060.json` ; captures locales `.godot/material-compressed-review/game-runtime-linux-p5/.godot/cinematic-landscape-qualified/`.

## C3 — Couverture nuageuse dynamique et projection solaire terrain

Premier prototype local : champ de densité périodique original R8 512² (256 Kio), seed 2026, génération CPU unique, nuages entre 160 et 260 m, période 1600 m, vent (7,-3) m/s. Couverture des trois profils 0,43/0,73/0,52 interpolée avec les presets. Raymarch demi-résolution adaptatif jusqu'à 48 échantillons, extinction Beer-Lambert et deux taps d'auto-ombrage approximatif, ciel analytique et disque solaire. Cubemap incrémentale 128, quatre taps et origine fixe ; phase et origine caméra limitées à 4 Hz pour réduire les invalidations. Le premier ciel temps réel 256 a bloqué le test GPU ; cette voie est abandonnée.

Ombres : essais natifs avec plan shadow-only alpha scissor, plan abaissé et plan opaque n'ont pas donné de différence significative, même en présence du soleil actif. L'occludeur géométrique expérimental CPU n'est pas intégré. La solution fonctionnelle de revue utilise une variante du shader terrain, les cartes et paramètres originaux intacts, et une BRDF directe Burley/GGX approximative. Elle atténue uniquement l'éclairage directionnel selon la densité projetée au plan médian 210 m, avec phase/soleil/couverture communs au ciel, transmission minimale 0,15. Ce n'est pas la BRDF native exacte, ni une shadow map de nuage, ni une intégration optique sur toute l'épaisseur. Les bâtiments, rochers et végétation ne reçoivent pas encore cette projection. Désactiver les nuages restaure le matériau et ciel natifs. F12 dans la scène paysage ; F10 ambiances, F11 brume.

RTX3060 Forward+ 1280×720 : 184 assertions ciblées, trois parcours FPS 909 ticks, neuf captures vérifiées. A/B/A avec même ciel et même shader terrain : 57,39 % pixels delta max canal >2/255, 93,78 % dans moitié inférieure, retour aucun pixel >2/255. Décalage vent 40 s : 85,34 % pixels diffèrent >2/255 (ciel et terrain ensemble). 240 images rotation par cas : GPU p50/p95 sans nuages 4,337/5,404 ms, avec nuages et terrain projeté 4,976/5,785 ms (+0,639 ms médiane, +14,7 %). Pas de répétitions randomisées, test mobile, benchmark complet, pluie, ni production. Dernier essai termine normalement malgré un avertissement de cache shader existant (_load_from_cache), sans erreur de script ou compilation shader. Nuages plus lisibles et bandes réduites, mais contours encore simplifiés et dessous trop uniformes ; aucun accord artistique définitif.

Rapport `docs/material-evidence/cinematic-cloud-c3-rtx3060.json`. Captures locales `.godot/material-compressed-review/game-runtime-linux-p5/.godot/cinematic-cloud-direct-final/` (sky.jpg, shadow.jpg et PNG). Suite : projection solaire cohérente sur tous les objets sans remplacer les BRDF, qualité des nuages et réflexion/éclairage indirect. Aucune promotion de matériau ni merge dev.

## C3/C4 — Projection native et comparaison d'éclairage indirect

Le précédent lot C4 local est repris et synchronisé avec le correctif C3. Huit cas GPU isolés (16 captures 512²) confirment les ombres directionnelles natives, y compris alpha-scissor et géométrie opaque. Le test diagnostique dans le vrai FPS produit des ombres avec un plan de 30 m à 8 m, mais s'arrête après trois paires par timeout ; la cause exacte de l'échec du grand plan précédent reste non isolée.

Nouveau `cinematic_cloud_native_shadow.gd` : 49 tuiles de 32 m à pas de 24 m, 10 m au-dessus du maximum de neuf échantillons de terrain, recadrage par grille autour de la caméra, même champ R8 et phase que le ciel. Correction de projection au plan médian 210 m, seuil alpha-scissor 1-couverture+0,06. Tuiles invisibles sauf ombres, couche dédiée aux casters solaires, masques des luminaires restaurés à la désactivation. Le terrain conserve désormais son shader PBR original ; aucun remplacement des shaders de bâtiment. L'ancien adaptateur direct terrain reste disponible pour reproduire C3. Solution native locale par défaut dans le paysage, pas une ombre volumétrique intégrée ni une couverture kilométrique complète.

Qualification RTX3060 Forward+ 1280×720 : quatre trajets, 329 ticks, 14 captures finales. Ombre A/B/A au même instant : 66,77 % des pixels modifiés de plus de 2/255 à l'extérieur et 26,06 % sous le sas ; retour aucun pixel au-delà de 2/255 dans les deux vues. Les portes et parois réagissent visiblement. Les rochers, la végétation et le personnage ne sont pas isolés individuellement dans ce test. Gaps de tuiles à faible soleil et stabilité temporelle à qualifier.

F5 cycle six modes : OFF, SSR, SDFGI, SDFGI+SSR, SSIL, SSIL+SSR. Tous réversibles sur la même Environment. SDFGI 4 cascades/0,5 m, énergie 0,55 ; SSR 48 pas ; SSIL rayon 2 m, intensité 0,35, sharpness 0,85. La comparaison historique SDFGI/SSR (10 captures et 1200 mesures, ancien adaptateur terrain) révèle un assombrissement moyen de 44,2 niveaux RGB sur 255 sous le sas. SSIL évite cet assombrissement massif mais n'apporte pas de gain de luminance mesuré : -1,56 niveau moyen dans la nouvelle comparaison, -2,41 avec SSR. L'apport reste discret et dépend de l'écran. Aucun profil indirect imposé par défaut.

Nouvelle comparaison statique 960 mesures GPU, 120 par état : extérieur OFF/SSIL/SSIL+SSR p50 5,085/5,494/5,982 ms ; intérieur 5,419/5,984/5,920 ms. Les retours OFF varient, pas de conclusion précise sur les différences de coût sans répétitions. 259 contrôles CPU réussis. L'avertissement de cache shader persiste mais les qualifications finales se terminent. Aucune qualification mobile, photométrique ou artistique finale, ni merge dev. Rapport : `docs/material-evidence/cinematic-coherence-c4-rtx3060.json` ; captures locales `.godot/material-compressed-review/game-runtime-linux-p5/.godot/cinematic-coherence-first/`.

Suite : calibration du rendu et exposition (C5), qualité des nuages/ombres en mouvement, matériaux réactifs au climat (C6), puis budgets multiplateformes (C7).
