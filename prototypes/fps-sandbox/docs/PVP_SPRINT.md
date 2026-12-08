# Sprint jouabilité PvP

Le serveur charge `res://labs/arena_lab/arena_lab.tscn` depuis le menu multijoueur. Arena Lab conserve les deux spawns protégés, l’entrepôt et ses rampes. Quatre tremplins cyan marqués LIFT permettent d’atteindre le toit. Des couvertures couvrent les voies latérales et les deux côtés du toit. La piscine d’Erwan reste accessible dans Movement Lab.

## Essai à deux

1. Sur deux postes, ouvrir le même commit avec Godot 4.7.2. Lancer `res://network/multiplayer_lab.tscn` avec F6.
2. Sur un poste, choisir **Héberger** et utiliser par exemple le port UDP **7001**. L’autre poste choisit **Rejoindre** avec l’adresse LAN de l’hôte et le même port. Il est aussi possible de lancer un serveur local séparé avec `godot --headless --path . res://network/multiplayer_lab.tscn -- --server --port=7001`.
3. **1** équipe le pistolet, **2** le P90, **3** le sniper. **Clic droit** ouvre la lunette FPS, **R** recharge. Tester le retour de la lunette au sprint, au rechargement et au changement d’arme. Les options de la lunette et les réglages du sniper sont dans `systems/gunplay/sniper_preview_config.tres`.
4. Traverser chacun les deux issues du spawn et les voies latérales. Prendre un tremplin vers le toit, échanger des tirs depuis les deux angles, puis vérifier les protections, les compteurs d’éliminations et la réapparition avec des munitions. Comparer les retours des deux joueurs sur le son et la réactivité.

## Validation et intégration

Depuis `prototypes/fps-sandbox`, lancer `./tests/run_arena_network_probe.ps1 -Godot <exécutable-console> -Port 17869 -PvpSprint`. Sous Linux, utiliser `./tests/run_arena_network_probe.sh --godot <exécutable> --port 17869 --pvp-sprint`.

Après validation humaine et autorisation de publication, publier la branche temporaire avec `git push -u origin feat/pvp-playability`, puis ouvrir une PR de la branche vers `dev`. Attendre la revue croisée et la CI avant la fusion. La fusion déclenche la préversion signée et le déploiement DEV automatique. Vérifier la préversion avec `gh run list --workflow "Release dev" -L 3` et `gh release list -L 5`, puis le déploiement selon `docs/runbooks/deploy.md` à la racine du dépôt. Attendre la fin de la partie en cours sur le serveur avant le basculement.

Les joueurs utilisent les archives client de la même préversion que le serveur DEV. Vérifier la version **0.6.4.3** et le SHA de la préversion avec `BUILD_INFO.txt` et les sommes SHA-256 de la release. Le changement de messages réseau exige des clients et un serveur compatibles. Les builds 0.6.4.2 sont refusés à la connexion.

Le test de boucle locale couvre les impacts à 24 m. L’essai réel avec Erwan et la comparaison subjective du son et de la maniabilité restent à faire.
