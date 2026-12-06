# FPS Sandbox

FPS Sandbox est un projet de FPS MMORPG sandbox futuriste et persistant destiné à être développé en open source. À terme, il doit réunir exploration, PvP, PvE, économie, construction et simulation de civilisation.

## Version 0.1.1

Cette version pose les fondations du projet et introduit **Movement Lab**, une carte de test de 100 × 100 m.

## Ouvrir le projet

1. Importer `project.godot` dans **Godot 4.7.2** avec le moteur de rendu **Forward+**.
2. Appuyer sur **F5** pour lancer la scène principale.
3. Ouvrir `labs/movement_lab/movement_lab.tscn` pour modifier la carte. Chaque zone a son propre groupe dans l'arbre de scène. Les primitives CSG portent aussi leurs collisions.

Une unité Godot représente un mètre. La grille trace des lignes tous les mètres et accentue les lignes tous les dix mètres.

## Prototype P0.3

F5 place le personnage au point d’apparition du Movement Lab et active sa caméra. Utiliser ZQSD ou WASD pour se déplacer, la souris pour regarder, Maj pour sprinter, Espace pour sauter et Ctrl pour s’accroupir. Échap libère le curseur et un clic gauche le capture de nouveau.

Pendant le sprint, appuyer sur **Ctrl** pour glisser. Pour recommencer, relâcher le sprint le temps de ralentir, puis reprendre de l’élan. **X** bascule la position allongée si la place le permet. Cette touche se configure dans l’InputMap avec l’action `toggle_prone`. Le lab comporte une piste plane avec un mur d’arrêt, deux pentes et deux tunnels de rampement.

Le panneau **F1** propose quatre profils expérimentaux — Original P0.2, Dynamique, Réaliste et Ostravon Hybrid — ainsi qu'un profil personnalisé. Les réglages sont classés en quatre catégories filtrables : **Déplacements**, **Postures**, **Glissade**, **Caméra et immersion**. Les boutons « Glissade : P0.3 » et « Glissade : P0.3.1 » chargent les deux variantes pour une comparaison directe, et « Immersion neutre » désactive les effets de caméra ajoutés. « Réinitialiser » restaure P0.2, la glissade P0.3 et une immersion neutre. Les profils prédéfinis conservent les réglages avancés courants. La hauteur et la longueur configurées de la capsule allongée s'appliquent à la prochaine entrée dans cette posture.

La variante expérimentale P0.3.1 de la glissade se déclenche dès 4,8 m/s, dure au plus 2 s, décélère de 3 m/s² et conserve 30 % du contrôle directionnel. Une courte mémoire de 0,15 s retient la commande d'accroupissement : un Ctrl pressé juste avant d'atteindre le seuil déclenche encore la glissade. La variante P0.3 reste disponible telle quelle pour la comparaison.

Les réglages et le dernier profil utilisé sont enregistrés localement dans `user://movement_settings.json`. Les fichiers de version 1 restent lisibles. Un nouvel enregistrement utilise la version 2.

Après avoir placé l’exécutable console Godot 4.7.2 dans le `PATH` sous le nom `godot`, lancer ces commandes depuis la racine du projet. Sous Windows, `godot` peut aussi être remplacé par le chemin vers l’exécutable console.

```powershell
godot --headless --path . --editor --import
godot --headless --path . --fixed-fps 60 --script res://tests/fps_controller_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/fps_feel_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/advanced_movement_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/p031_movement_test.gd
```

Le test termine avec le code 1 si une vérification échoue. La prise en main au clavier et à la souris ainsi que les sensations de déplacement se valident en jeu.

## Organisation

| Dossier | Rôle |
| --- | --- |
| `player/` | Contrôleur et représentation locale du joueur |
| `world/` | Scènes et données du monde de jeu |
| `labs/` | Cartes de test isolées, dont Movement Lab |
| `systems/` | Systèmes de jeu partagés |
| `network/` | Code de communication et de réplication |
| `assets/` | Ressources réutilisables |
| `ui/` | Interfaces en jeu |
| `tests/` | Tests du projet |
| `docs/` | Documentation et feuille de route |

Voir [la feuille de route](docs/ROADMAP.md) et [l’historique des versions](CHANGELOG.md).
