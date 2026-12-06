# Historique des versions

## P0.2.2 — Déplacement hybride (expérimental, non validé)

- Correction du blocage en haut des escaliers avec le profil Réaliste : le contact avec la contremarche annulait la vitesse horizontale et la faible accélération ne permettait plus de franchir la marche suivante. `_try_step_up` restaure désormais la vitesse visée après la montée d’une marche.
- Descente d’escaliers : le corps reste collé aux marches au lieu de décrocher et de chuter librement ; `FpsController` émet `stepped_down` et la couche caméra absorbe chaque descente de marche comme une montée. L’escalier haut du laboratoire (marches de 0,34 m, plus étroites que la capsule) reste une limite géométrique connue.
- Ajout du profil expérimental « Ostravon Hybrid », compromis mesuré entre Dynamique et Réaliste : marche 4,4 m/s, sprint 7,5 m/s, accélération 19 m/s², décélération 17 m/s², sensibilité souris 0,115, contrôle aérien 0,30, FOV 74°, head bob 0,017 m, FOV de sprint 82°, lissage caméra escaliers 0,72.
- Les réglages F1 sont persistés localement (`user://movement_settings.json`, version 1) et restaurés au lancement, y compris le dernier profil utilisé et le profil personnalisé. Un format inconnu ou corrompu retombe sur les valeurs de lancement.
- Ajout du profil personnalisé : « Enregistrer le profil personnalisé » capture les valeurs courantes, « Charger le profil personnalisé » les restaure.
- Les valeurs des profils sont centralisées dans `player/movement_profiles.gd` et la persistance dans `player/movement_settings_store.gd`.
- Tests : `fps_controller_test.gd` passe à 47 vérifications (dont un cas de régression à faible accélération sur les deux escaliers), `fps_feel_test.gd` à 71 vérifications (escaliers pour les quatre profils, descente d’escaliers, profil Ostravon Hybrid, profil personnalisé et persistance).

## P0.2.1 — Sensations de mouvement (expérimental, non validé)

- Transitions marche/sprint/arrêt lissées ; le taux de virage utilise désormais l’accélération au lieu de la décélération.
- Couche caméra visuelle séparée de la physique : head bob léger, FOV de sprint progressif, lissage vertical des marches d’escalier.
- Panneau de réglages accessible avec F1 : 10 paramètres modifiables en temps réel, réinitialisation P0.2 et profils Dynamique/Réaliste expérimentaux.
- Ajout de `tests/fps_feel_test.gd` (43 vérifications) en complément des 45 vérifications existantes.

## 0.1.1

- Mise en place de l’arborescence et de la documentation du projet.
- Ajout du Movement Lab comme scène principale. La carte présente des escaliers, des rampes, des obstacles, des plateformes de saut, des couloirs et des passages bas.
- Ajout d’une grille métrique, de collisions statiques, d’un point d’apparition et d’une caméra de survol.
