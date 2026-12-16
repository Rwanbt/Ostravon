# Shader, Light & Météo — laboratoire local

Depuis le menu principal du projet de revue local, sélectionner **Shader, Light & Météo**. Le laboratoire réutilise le paysage et le sas FPS existants. Il ne modifie ni les matériaux maîtres, ni les préférences joueur, ni les scènes de production. Il prend en charge Forward+, Mobile et Compatibility avec les replis décrits ci-dessous, et nécessite la bibliothèque graphique locale vérifiée ; ces ressources ne sont pas incluses dans les exports publics.

## Démarrage Linux

Depuis `prototypes/fps-sandbox`, avec le runtime importé `game-runtime-linux-p5` déjà préparé :

```bash
bash tools/materials/run_shader_light_weather_lab.sh
```

Le lanceur prépare un runtime isolé par révision Git à partir du projet courant et de la bibliothèque de revue locale vérifiée. Il conserve les captures des anciens runtimes, réimporte les ressources lors de la première utilisation, synchronise les scripts de revue et ouvre explicitement le menu principal. `--renderer mobile` ou `--renderer gl_compatibility` sélectionne explicitement le backend pour cette session (Forward+ par défaut). `--check` vérifie le menu et le lab sans ouvrir de fenêtre. Aucun téléchargement de ressources ni régénération des textures. Le runtime local est sous `.godot/material-compressed-review/`. Si celui-ci est absent, il faut d'abord préparer/importer la bibliothèque de revue avec les outils existants. Les profils persistants du lanceur sont écrits dans `.local_profiles/shader-light-weather/` du projet source, hors Git et hors du cache Godot. Le dossier peut être configuré via `OSTRAVON_SHADER_LAB_PROFILE_DIR` (chemin absolu).

## Utilisation

- **Lumière** : ambiance de départ, orientation, énergie et taille solaire, couleurs, ambiance, éclairage indirect, exposition et modelé.
- **Météo** : nuages, couverture, qualité de densité, phase et vent, pluie visible, vitesse de chute et visibilité des gouttes, ombres, brumes, diffusion et profondeur.
- **Shader** : récepteurs natifs/terrain/PBR, ombres progressives expérimentales, humidité du terrain et des surfaces, accumulation/séchage, protection sous abri, variations, anti-répétition, normales, rugosité et répétition des textures.
- **Rendu** : échantillons des nuages, projection préintégrée, découpage de cuisson, demande HDR. Les diagnostics affichent FPS, temps GPU lorsqu'il est disponible, état du cache et nombre de récepteurs.
- **Profils** : sauvegarde JSON version 13 (lecture et migration des versions 1 à 12), chargement, remplacement et suppression avec confirmation, réinitialisation, comparaison A/B séquentielle et capture PNG sans interface. La comparaison conserve les réglages, pas un deuxième viewport simultané ; désactiver l'animation du vent pour des comparaisons reproductibles. Les captures n'ont pas valeur de benchmark HDR.

Les champs numériques associent un curseur à une saisie précise. Les modifications sont regroupées sur 150 ms afin d'éviter une recuisson à chaque événement de glissement. F2 passe du panneau à la navigation FPS ; F2 ou Échap reviennent aux réglages. Les trois boutons de vue permettent de se placer dans le paysage, à l'entrée et dans le sas. La scène de revue FPS historique conserve ses propres raccourcis.

Le modèle C6 enregistre aussi les niveaux réels de mouillage lorsqu’une simulation est active. Les curseurs humidité sont les valeurs manuelles ou initiales ; les diagnostics montrent les valeurs courantes. En simulation, la pluie relative 0–1 pilote le mouillage indépendamment du preset ; le temps de mouillage/séchage est une constante de temps exponentielle (63 % du changement en une constante), pas la durée de saturation complète. L’option humidité selon météo concerne le sol en mode manuel.

Les profils ne modifient pas les presets intégrés. Ils contiennent les paramètres de revue et la phase du ciel (bornée à 7200 s), pas une copie de textures ni la position du joueur. Un fichier invalide est refusé ; les valeurs inconnues, non finies ou hors limites sont rejetées. Les noms utilisent les lettres ASCII, chiffres, espaces, tirets et underscores. La demande HDR peut rester en SDR si l'écran ne la prend pas en charge.

## Qualification

Tests : `tests/shader_light_weather_profile_test.gd` (31 contrôles), `tests/shader_light_weather_lab_probe.gd` (32 contrôles : parcours menu, budgets, signaux UI et rendu Forward+), `tests/cinematic_lighting_test.gd` (37), `tests/cinematic_cloud_layer_test.gd` (30). Le test GPU écrit des captures 1280×720 et un rapport dans un dossier de revue distinct. Les tests ne modifient pas les profils utilisateur. Le rapport final est `docs/material-evidence/shader-light-weather-lab-rtx3060.json`.

Limites : contrôles de matériaux centrés sur le terrain, pas d'édition de code shader ni de matériaux individuels dans ce panneau (le Material & Shader Lab reste disponible pour ces derniers). Les modes indirects, la transmission PBR et le HDR gardent leurs limites de qualification précédentes. Pas d'export public, pas de validation Windows/macOS/mobile. La qualité artistique du ciel et du paysage reste à améliorer.

C6.1 : 49 paramètres, 11 contrôles du modèle et de la migration, 41 contrôles GPU sur le climat, 26 de non-régression du lab. Les profils v1 et v2 restent lisibles. Voir `docs/CINEMATIC_LIGHTING_ROADMAP.md` pour les limites de la protection sous abri et du film d’eau. Les flaques et les impacts ne sont pas encore implémentés.

C6.2 : 53 paramètres. Dans Météo, activer « Pluie visible (3D) », régler son intensité relative, le vent, la vitesse de chute et la visibilité. Dans Rendu, choisir un budget 2048/8192/16384. La protection par le toit de Shader agit aussi sur les gouttes. L’accumulation et le séchage restent indépendamment activables. Le profil enregistre les réglages, pas la phase exacte des gouttes ; les comparaisons A/B pluie animée ne sont donc pas pixel-identiques. La pluie utilise une enveloppe statique du toit du sas et n’est pas encore un système général de collision.

### Intégration dans dev

Les suites autonomes sont enregistrées dans `tests/scenarios.txt` avec les résumés standard du lanceur CI. Les vérifications nécessitant les ressources de revue locales restent des probes explicites : `material_artistic_rgb_actual_probe.gd`, `material_organic_rgb_probe.gd` (argument : révision réelle), `material_arena_live_probe.gd` (runtime compressé importé) et `material_realism_paving_mesh_probe.gd` (carte de profondeur originale épinglée). Elles ne sont pas remplacées par des résultats synthétiques en CI. Les ressources et préférences locales ne sont pas exportées sur le serveur.

Après intégration de dev (004dae1), préparation d’un nouveau runtime local et réimport des 18 candidats + 4 matériaux de revue : 26/26 contrôles GPU de l’interface et du parcours réussis. Rapport `docs/material-evidence/shader-light-weather-lab-integrated-rtx3060.json`. L’ancien runtime était incompatible avec les composants de navigation ajoutés à dev.

### C6.3 — Flaques expérimentales

56 paramètres. Dans Shader, activer les flaques, régler la rétention (0–1) et la rugosité de l’eau (0,035–0,25). L’humidité existante fait croître ou rétrécir le masque ; les pentes fortes, l’herbe et le toit limitent la couverture. Dans Lumière, comparer le mode SSR aux reflets du ciel natifs. Le shader ne simule ni volume d’eau, ni drainage physique, ni hauteur de surface libre. Les microdépressions sont procédurales, et la protection sous abri reste propre au sas. Le profil de référence reste sec, flaques désactivées. Migration v1–v3 sans perte des paramètres existants.

### C6.4 — Ondulations

60 paramètres, profils v5 (migration v1–v4). Dans Shader, activer les ondulations sur les flaques, régler leur amplitude et la phase. La pluie relative existante pilote les événements. Désactiver l'animation pour comparer une phase fixe. La phase est sauvegardée ; l'enveloppe transitoire de pluie n'est pas persistée. Pas de collision individuelle ni de projection de gouttes.

### C6.5 — Ruissellement

65 paramètres, profils v6 avec migration v1–v5. Dans Shader, activer le ruissellement, régler l'intensité, la vitesse, l'animation et la phase. Les surfaces doivent être humides ; le toit réduit l'effet. Les réglages s'appliquent aux matériaux architecturaux compatibles et aux ORM adaptés en PBR continu. Les traînées sont une approximation optique : pas de transfert de masse, de drainage ni de gouttes tombant du toit.

### C6.6 — Végétation réactive

70 paramètres, profils v7 migrables depuis v1–v6. Dans Shader, activer la végétation réactive, régler la réponse à l'humidité, la flexion au vent, l'animation et la phase. Les touffes utilisent l'humidité des surfaces et le vecteur de vent existants ; le mouvement reste borné, sans modifier les instances. Le mode PBR continu conserve les paramètres. Effet désactivé par défaut, pas de simulation des arbres, de croissance ou de collision des feuilles.

### C6.7 — Neige, givre et condensation

79 paramètres, profils v8 migrables depuis v1–v7. Dans Shader, activer les effets froids et régler les couvertures manuelles ou activer l'évolution thermique simplifiée. Températures air/surface, humidité relative et intensité de neige pilotent l'évolution des couvertures ; les diagnostics montrent leurs niveaux réels. Les profils enregistrent l'état réel en simulation. Les dépôts sont des approximations optiques, sans flocons visibles, épaisseur de neige, fonte transférée à l'eau, changement de friction ni buée sur verre. L'option protection par le toit existante réduit les dépôts de neige et de givre ; la condensation peut se produire sous abri.

### C6.7b — Neige visible

83 paramètres, profils v9 migrables depuis v1–v8. Dans Météo, activer la neige 3D, régler l'intensité de neige (partagée avec l'accumulation), la vitesse de chute et la visibilité. Le vent est partagé avec la pluie. Dans Rendu, choisir le budget de flocons. Pluie et neige peuvent coexister. La protection sous abri reste limitée au toit du sas et à la trajectoire moyenne ; aucun dépôt individuel ni collision de flocon. La phase des particules n'est pas sauvegardée.

### C6.7c — Relief neigeux

85 paramètres, profils v10 migrables v1–v9. Dans Shader, activer les effets froids, choisir une couverture de neige, activer le relief neigeux et régler l'épaisseur maximale (0–0,12 m). Le relief est un déplacement visuel du terrain proche, limité par la couverture et l'exposition ; il préserve la fondation du sas et s'atténue avant le premier anneau LOD. Le maillage CPU et les collisions ne changent pas : il ne faut pas utiliser cette épaisseur pour une mesure de gameplay. Les flaques sont atténuées sous le dépôt. La neige distante conserve son rendu optique.

### C6.7d — Eau de fonte

89 paramètres, profils v11 migrables v1–v10. Dans Shader, activer les effets froids, l'évolution thermique et l'eau de fonte ; choisir la fraction retenue et la constante de drainage. Activer les flaques pour voir l'eau stagnante. La réserve peut également être réglée manuellement pour une comparaison statique. Le diagnostic affiche la réserve et l'humidité effective du sol ; le curseur d'humidité du sol reste sa valeur de base. La réserve est sauvegardée séparément et n'est alimentée que par la fonte simulée, pas par l'édition de la couverture. Les valeurs sont normalisées, pas des volumes physiques. Pas de re-gel ni de drainage spatialisé. Désactiver l'eau de fonte masque sa contribution sans effacer la réserve ; la simulation de cette réserve est suspendue lorsque les effets froids, la fonte ou l'évolution thermique sont désactivés.

### Correction des ombres du paysage

Le biais de l'ombre directionnelle du paysage est calibré à 0,10 pour sa portée de 110 m, contre 0,025 hérité du passage industriel. Ce réglage interne ne change pas les 89 champs du profil v11. Les stries observées sur la neige et le sol sec à 37° disparaissent dans les vues testées, en conservant les ombres. Les angles extrêmes et le risque de décollement des ombres sur d'autres géométries restent à qualifier.

### C6.8 — Éclaboussures 3D

94 paramètres, profils v12 migrables v1–v11. Dans Météo, activer les éclaboussures 3D, régler la visibilité, l'animation et la phase. Les impacts suivent l'intensité de pluie et l'humidité effective ; ils sont indépendants du bouton de visibilité des gouttes. Dans Rendu, choisir 256, 576 ou 1024 cellules d'événements. La protection sous abri est partagée avec les précipitations. Les projections sont des gouttelettes balistiques visuelles sur le terrain proche et les dalles connues du sas, sans collision individuelle ni couplage aux anneaux des flaques. Les dépôts de neige réduisent l'effet globalement. Phase sauvegardable, hauteur du terrain mise en cache à la première activation.

### C7.1 — Budgets et moteurs

Onglet Rendu : trois boutons reproductibles Économique / Équilibré / Cinématique. Sur Forward+, respectivement 8/16/24 échantillons nuageux, forme référence/détail/volume, récepteur natif/natif/PBR continu, indirect désactivé/SSIL/rebonds + SSIL, profondeur et brumes locales seulement en Cinématique. Budgets pluie et neige 2048/8192/16384, éclaboussures 256/576/1024 cellules, découpage de cuisson 4/2/1 bandes. Les niveaux de précipitation, humidité, température et couvertures sont conservés. Mobile utilise un ciel optique monocouche sans passe volumétrique, Compatibility le ciel physique natif sans nuages personnalisés ; les récepteurs PBR continus, l'indirect expérimental, l'exposition automatique, le HDR, les brumes locales et le cache avancé sont neutralisés sur ces deux moteurs. Les profils chargés sont adaptés en mémoire et les replis sont signalés ; un nouvel enregistrement contient les réglages effectifs, pas les réglages refusés. Aucun changement de format (94 paramètres, v12), de moteur global ni de préférence joueur. La sélection du moteur est faite au démarrage, pas à chaud. Qualification fonctionnelle des trois backends Linux sur RTX 3060, pas sur appareil mobile. Le rendu Compatibility garde des stries résiduelles et le ciel simplifié Mobile reste plat ; ces deux backends ne sont pas artistiquement validés.

### C7.2 — Benchmark de parcours reproductible

Le banc `tests/shader_weather_route_benchmark.gd` exécute neuf parcours par moteur, 240 images mesurées et 90 images de chauffe par parcours, dans une scène de stress climatique. Depuis un runtime de revue importé, synchroniser les trois scripts `tests/shader_weather_{benchmark_stats,benchmark_stats_test,route_benchmark}.gd` et leurs dépendances de test existantes, puis lancer par exemple :

```bash
godot --path "$runtime" --display-driver wayland --windowed --resolution 1280x720 --rendering-method forward_plus --script res://tests/shader_weather_route_benchmark.gd -- res://.godot/route-benchmark-nouvel-essai forward_plus prewarm
```

Le dossier de sortie doit être neuf. `prewarm` est facultatif et précède la matrice par un parcours de chauffe complet de chaque budget. Pour les autres moteurs, remplacer les deux occurrences de `forward_plus` par `mobile` ou `gl_compatibility`. Les rapports intermédiaires `partial.json` sont mis à jour après chaque parcours et `report.json` identifie une matrice complète. `tools/materials/summarize_weather_benchmark.py` accepte un rapport complet par moteur et `--out chemin.json`, refuse les matrices incomplètes, conserve les répétitions et les statistiques par segment, et inscrit le SHA-256 des données brutes. Les chiffres GPU ne sont pas un FPS uncapped ; les temps inter-image sont mesurés avec limite 60 FPS. Aucun nouveau paramètre de profil. Voir les rapports C7.2 et la roadmap pour les chiffres et limites de qualification.

### C7.3 — Mémoire et capacité des effets

Le diagnostic du panneau affiche les allocations GPU suivies par Godot, les textures et les buffers en Mio ; ce n'est pas la résidence VRAM physique du processus. Les buffers pluie/neige/éclaboussures sont dimensionnés à la qualité sélectionnée, libérés quand l'effet est désactivé et conservés lorsque seule l'intensité passe à zéro. Le réglage d'intensité ne réalloue pas le buffer. Aucun changement du format v12 (94 réglages). Les sondes `tests/shader_weather_memory_probe.gd`, `tests/shader_weather_memory_parity_probe.gd` et `tests/shader_weather_resource_audit_probe.gd` mesurent les états, la parité visuelle et l'inventaire des ressources respectivement. Depuis un runtime importé et synchronisé, exécuter par exemple `godot --path "$runtime" --display-driver wayland --windowed --resolution 1280x720 --rendering-method forward_plus --script res://tests/shader_weather_memory_probe.gd -- res://.godot/weather-memory-nouvel-essai bounded`. Les deux autres sondes utilisent un unique argument de sortie neuf, préfixé `res://.godot/weather-memory-parity-` et `res://.godot/weather-resource-audit-` respectivement. L'audit NVIDIA est facultatif sur Linux et ne conserve que la mémoire attribuée au PID du jeu ; le RSS est également relevé uniquement dans les sondes. Les ressources et la mémoire du pilote peuvent rester en cache après déchargement. Voir la roadmap pour les chiffres et limites.

### C7.4 — Qualité GPU adaptative

Dans Rendu, choisir d'abord les budgets manuels (plafond), activer Qualité GPU adaptative, sélectionner la cible 30/60/90/120 FPS, puis F2 pour jouer. La cible désigne un temps GPU, ne modifie pas la limite FPS. Le contrôleur réduit la densité des précipitations et les pas du ciel, étale les cuissons nuageuses, puis restaure graduellement le plafond. Les phénomènes météo et le modèle d'éclairage restent identiques. Les mesures sont suspendues en édition et hors focus. Le diagnostic indique le palier, p90 et nombre de changements. Désactiver l'option restaure le plafond ; modifier les réglages, appliquer un autre budget, charger un profil, comparer A/B ou capturer une image quitte l'adaptation. Les profils sauvegardent le plafond manuel et l'état climatique, pas l'état temporaire du contrôleur. Aucun changement de format (94 paramètres v12). Le banc `tests/shader_weather_adaptive_playable_probe.gd` vérifie les transitions via des temps injectés, puis les mesures GPU réelles dans un harnais indépendant. La qualification de la boucle en fenêtre active reste nécessaire : le compositeur Wayland n'a pas accordé le focus aux essais automatisés. Voir la roadmap pour les chiffres et limites.

### C7.5 — Qualification d'endurance

Synchroniser `tests/shader_weather_endurance_probe.gd` et les dépendances des bancs précédents (`shader_weather_route_benchmark.gd`, `shader_weather_benchmark_stats.gd`, `cinematic_puddle_playable_probe.gd`, `shader_light_weather_lab_probe.gd`) dans un runtime de revue importé à jour. Exemple depuis le projet :

```bash
python3 tools/materials/run_weather_endurance.py --runtime "$runtime" --renderer forward_plus --name desktop-60s --frames 3600 --target 120 --resolution 1280x720 --focused
```

Le mode `--focused` mesure le callback de production avec le vrai focus ; laisser la fenêtre active. Sans cette option, le banc utilise les temps GPU réels dans un harnais indépendant. La résolution effective est enregistrée, et un résultat inférieur à la demande ou sans mesures GPU complètes retourne le code 2 (rapport fonctionnel conservé). `--frames` accepte 1200–21600, par multiples de 240 ; `--godot` permet de choisir l'exécutable, `--display-driver` est facultatif. Les rapports et captures restent dans `.godot/weather-endurance-<nom>/` du runtime ; les checkpoints `partial.json` permettent de lire les résultats intermédiaires. Le banc ne modifie pas le profil utilisateur, ne constitue pas un export mobile et ne garantit pas les FPS affichés. Résultats Linux RTX 3060 dans la roadmap ; autres appareils non qualifiés.

### C8.1a — Irradiance naturelle

Dans Lumière, activer « Irradiance naturelle (exp.) » pour comparer un équilibre soleil/ciel natif dépendant de la couverture nuageuse, sans changer l'exposition, la brume ou l'étalonnage. L'option prend la priorité sur l'ancien modelé lumière/ombre s'ils sont tous deux actifs. Désactivée par défaut ; profils v13 (95 paramètres), lecture et migration v1–v12. Les valeurs sont des réglages artistiques en unités Godot, pas des mesures photométriques ou une nouvelle solution de GI. Le comparatif a été qualifié sur Forward+ uniquement ; l'effet reste volontairement modéré.

### C8.1b — Lumière spatiale du sas

Dans Lumière → Éclairage indirect, sélectionner « Lumière spatiale du sas ». Ce mode expérimental Forward+ combine les trois rebonds locaux avec estimation de visibilité statique du ciel et quatre downlights à ombres natives alignés sur les luminaires existants. Il ne modifie pas les réglages soleil/ciel/exposition et n'est pas une solution d'illumination globale. Les anciens modes restent disponibles ; les sources originales sont restaurées à la sortie du mode. Profils v13, 95 champs, nouvelle valeur indirect=8 (les anciens profils restent valides). Les moteurs réduits appliquent le repli indirect=0. Coût GPU supplémentaire non qualifié ; voir la roadmap et les comparatifs C8.1b.

### C8.2a — Volume nuageux sculpté

Dans Météo → Densité des nuages, choisir « Volume sculpté (exp.) » (Forward+ uniquement). Comparer au mode « Volume 3D » en figeant le vent et en conservant exactement l'ambiance et la phase. Les ombres natives et la cuisson optique utilisent le modèle sélectionné ; la carte est invalidée au changement de modèle. Pour les récepteurs PBR continus, conserver « Projection préintégrée » activée afin de bénéficier du volume réel après cuisson ; sans elle le repli macro historique reste actif. Dans Rendu, les pas volumétriques 8/12/16/24 influencent le coût du mode sculpté ; l'adaptation GPU continue de s'appliquer. Les budgets manuels prédéfinis ne sélectionnent pas encore le nouveau mode. Le réglage est sauvegardé dans les profils v13 sans champ supplémentaire (cloud_shape=3). En scène paysage, Maj+F12 cycle désormais quatre formes. Voir les rapports C8.2a et la roadmap pour la comparaison réelle et les limites : nouveau mode de revue, pas une qualité finale ni une qualification mobile.

### C8.2b — Volume atmosphérique

Dans Météo → Densité des nuages, choisir « Volume atmosphérique (exp.) » (Forward+). Ce mode 4 utilise une couche 720–1080 m et une carte météo périodique de 9,6 km ; le vent est exprimé en m/s et les ombres partagent la nouvelle géométrie. Figer le vent pour la comparaison A/B avec « Volume sculpté (exp.) ». La projection préintégrée est recommandée avec les récepteurs PBR continus. Les profils v13 enregistrent cloud_shape=4 sans nouveau champ ; les budgets prédéfinis ne sélectionnent pas ce mode. Maj+F12 dans le paysage historique cycle cinq modes. La nouvelle échelle n'est pas encore une atmosphère planétaire ou une météo régionale. Les captures et limites de qualification sont documentées dans C8.2b.

### C8.3 — Relief du laboratoire

Le paysage de revue utilise par défaut le maillage affiné de 172400 triangles (ancienne version conservée pour les bancs). La zone jouable et sa collision restent identiques. Le placement des détails suit désormais les triangles rendus. Aucun nouveau paramètre de profil ; C8.3 reste une amélioration locale du laboratoire, sans qualification mobile. Voir la roadmap pour les mesures et les limites visuelles.

### C8.4a — Végétation et détails naturels

Sur Forward+, le laboratoire utilise quatre morphologies végétales et une distribution spatiale plus dense (43431 éléments), avec 649 rochers. Mobile et Compatibility conservent le dressing léger. Les réglages Végétation réactive, vent, humidité, phase et récepteurs PBR restent les mêmes ; aucun champ de profil supplémentaire. La densité et les deux niveaux géométriques sont fixes dans le monde pour cette itération. Les anciennes instances restent disponibles pour le banc A/B/A. La qualification de coût sur appareils modestes et l'extension du couvert lointain restent ouvertes.

### C8.4b — Couvert distant et matériau des feuilles

Forward+ ajoute des arbustes distants jusqu'aux zones de ±512 m, avec un budget fixe. Dans Shader, activer « Végétation réactive » pour bénéficier des nervures et variations de rugosité des feuilles en plus du vent et de l'humidité. Les anciens matériaux sans UV dédiées et le repli Mobile/Compatibility sont préservés. Le couvert est actuellement statique en distance ; le prochain lot traite les LOD dynamiques et les coûts en déplacement.

### C8.4c — Optique foliaire

Le réglage existant « Végétation réactive » active la réponse optique des feuilles UV2 du dressing affiné : transmission en contre-jour, pigmentation, microrelief des nervures, rugosité sèche/humide. Les tiges et masses lointaines ne reçoivent pas cette transmission fine. La variante PBR continue tient compte des ombres nuageuses ; les ombres natives restent prises en charge. Aucun nouveau champ de profil. Le réglage désactivé restitue le matériau historique ; voir C8.4c pour les comparatifs GPU et les limites de l'approximation.

### C8.4d — Sénescence des feuilles

Dans Shader, activer « Végétation réactive », puis régler « Sénescence des feuilles » de 0 (vert de référence) à 1 (vieillissement marqué). La pluie modifie l'aspect humide sans annuler le vieillissement. Le réglage est sauvegardé dans les profils v14 et les profils v1–v13 sont migrés avec une valeur de 0. Le traitement ne change ni la géométrie ni les tiges et masses lointaines. Il s'agit d'une approximation artistique manuelle, pas d'un cycle de saisons.

### C8.4e — Matériaux botaniques

« Végétation réactive » active désormais l'atlas botanique partagé sur le dressing affiné Forward+ : nervures adaptées aux quatre morphologies, pigmentation, microrelief et réponse de la cuticule humide. Les reflets sont atténués en natif et en PBR continu. Aucun champ de profil supplémentaire ; les profils v14 avec végétation active utilisent le rendu amélioré. La désactivation conserve la référence inactive. Les tiges et masses lointaines ne reçoivent pas le traitement foliaire. Voir C8.4e pour la reproduction de l'atlas et les mesures.

### C8.4f — Écorce et rameaux secs

Sur le dressing Forward+, les arbustes disposent de branches effilées en volume. « Végétation réactive » active les fibres et fissures de l'écorce et du bois sec, la réponse humide et la compatibilité avec les ombres PBR continues. Les feuilles et les tiges non ligneuses conservent leurs matériaux ; le curseur de sénescence n'altère pas le bois. Aucun changement de format de profil. Voir C8.4f pour les budgets et limites de qualification.

### C8.4g — Mousses et lichens

Sur Forward+, « Végétation réactive » active la colonisation procédurale des rochers et du bois des arbustes. L'humidité influence la couleur et la rugosité, et le couvert froid reste applicable. La colonisation est statique, sans simulation de croissance ; aucune texture, géométrie ni entrée de profil supplémentaire. Les rochers utilisent une copie locale du shader de surface ORM partagé, avec une réponse climatique également en natif. Désactiver la végétation réactive retire le couvert biologique, sans retirer le shader de roche ni ses effets climatiques. Voir C8.4g pour les comparatifs et les limites.

### C8.4h — Litière et humus

Sur Forward+, le terrain de revue utilise une carte locale dérivée du dressing. « Végétation réactive » active les feuilles mortes, brindilles et humus ; « Sénescence des feuilles » influence la densité des débris. Les flaques et la neige restent composées avec le couvert. Aucun nouveau champ de profil, aucune géométrie ou collision supplémentaire. La décomposition est une apparence statique, pas une simulation biologique. Voir C8.4h pour la qualification et les limites.

### C8.5a — LOD dynamique de la végétation

En Forward+, les lots détaillés du paysage changent automatiquement de maillage en fonction de la distance à la caméra (32/44 m avec hystérésis). Les instances et matériaux sont conservés. Le diagnostic indique le nombre de lots réduits et le nombre de triangles végétaux actifs avant culling, rapporté à la géométrie de référence. Le réglage Végétation réactive continue à gérer les effets climatiques indépendamment du LOD ; aucun nouveau champ de profil. Les backends réduits gardent leur géométrie historique. Voir C8.5a pour les mesures et limites.

### C8.5b — Candidats d'optimisation des matériaux

Le laboratoire Forward+ dispose de deux contrôles internes de comparaison : `set_organic_detail_lod()` (fondu des microdétails à distance) et `set_terrain_sparse_layers()` (évite les lectures des couches de poids exactement nul). Les deux restent désactivés par défaut, car les gains GPU ne sont pas stables. Aucun nouveau champ de profil et aucune réduction automatique du détail. Le LOD géométrique de C8.5a reste actif. Voir les rapports C8.5b pour les mesures, le protocole et la limite VSync.

### C8.5c — Diagnostic des coûts GPU

Le banc de développement `tests/cinematic_render_cost_probe.gd` compare des ablations réversibles sur un profil météo figé à trois échelles internes 3D. Argument utilisateur supplémentaire `shadows` : banc ciblé sur les casters et distances d'ombre à 1080p nominal. Rapports JSON avec mesures brutes GPU, mémoire et dérive des références. Aucun changement de profil ou de réglage de rendu par défaut. Voir C8.5c pour les limites de mesure et les priorités d'optimisation.

### C8.5d — Cache optique publié sans attendre la météo

La fin de cuisson transmet immédiatement la texture de projection aux adaptateurs natif et terrain, même lorsque le directeur est figé. La référence du banc de coût vérifie le cache effectivement attaché avant chronométrage. L'argument `cache` compare le repli direct, le cache et le candidat UV au vertex (fixture de test, non actif dans le runtime). Aucun nouveau réglage utilisateur. Les mesures historiques C8.5c sont à distinguer du régime stabilisé C8.5d.
