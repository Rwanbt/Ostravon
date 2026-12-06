# FPS Sandbox

FPS Sandbox est un projet de FPS MMORPG sandbox futuriste et persistant destiné à être développé en open source. À terme, il doit réunir exploration, PvP, PvE, économie, construction et simulation de civilisation.

## Version 0.1.1

Cette version pose les fondations du projet et introduit **Movement Lab**, une carte de test de 100 × 100 m.

## Ouvrir le projet

1. Importer `project.godot` dans **Godot 4.7.2** avec le moteur de rendu **Forward+**.
2. Appuyer sur **F5** pour lancer la scène principale.
3. Ouvrir `labs/movement_lab/movement_lab.tscn` pour modifier la carte. Chaque zone a son propre groupe dans l'arbre de scène. Les primitives CSG portent aussi leurs collisions.

Une unité Godot représente un mètre. La grille trace des lignes tous les mètres et accentue les lignes tous les dix mètres.

## Prototype P0.2

F5 place le personnage au point d’apparition du Movement Lab et active sa caméra. Utiliser ZQSD ou WASD pour se déplacer, la souris pour regarder, Maj pour sprinter, Espace pour sauter et Ctrl pour s’accroupir. Échap libère le curseur et un clic gauche le capture de nouveau.

Le panneau **F1** propose quatre profils expérimentaux — Original P0.2, Dynamique, Réaliste et Ostravon Hybrid — ainsi qu’un profil personnalisé. Les réglages et le dernier profil utilisé sont enregistrés localement dans `user://movement_settings.json` et restaurés au lancement.

Après avoir placé l’exécutable console Godot 4.7.2 dans le `PATH` sous le nom `godot`, lancer ces commandes depuis la racine du projet. Sous Windows, `godot` peut aussi être remplacé par le chemin vers l’exécutable console.

```powershell
godot --headless --path . --editor --import
godot --headless --path . --fixed-fps 60 --script res://tests/fps_controller_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/fps_feel_test.gd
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
