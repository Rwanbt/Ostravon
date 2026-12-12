# World Lab à deux

Utiliser la même release DEV sur les deux postes et activer le VPN existant.
Le serveur conserve une seule carte active par session. À la connexion,
il annonce la carte et vérifie la version ainsi que l’empreinte du manifeste
pour l’Open World Lab.

## Rejoindre le serveur DEV OVH

Après publication et installation de la release commune, ouvrir **Multijoueur**,
saisir son pseudo et rejoindre **10.77.0.1**, port UDP **7000**. Le serveur
DEV démarre l’Open World Lab par défaut. Les clients chargent la carte active
automatiquement. Le champ **Carte de l’hôte** s’applique à **Héberger**.

## Héberger ou tester localement

Dans le menu multijoueur, choisir **Arena PvP** ou **Open World Lab** puis
**Héberger**. Pour lancer un serveur local sans interface et vérifier le mode DEV :

```powershell
& $Godot --headless --path . res://network/multiplayer_lab.tscn -- --server --channel=dev --port=17872
& $Godot --path . res://network/multiplayer_lab.tscn -- --join=127.0.0.1 --port=17872 --name=Scott
```

Le serveur peut démarrer en **Arena PvP** avec `--arena`. `--world-lab` force
l’Open World Lab sur un canal de test. L’adresse, le port et les services OVH
existants sont communs aux deux cartes. Passer d’une carte dédiée à l’autre
nécessite un redémarrage du serveur avec la configuration correspondante.

## Périmètre

Les deux joueurs partagent la simulation de déplacement existante, leurs
avatars et leur présentation. Le serveur charge les collisions Terrain3D
en mode Full Game. Les arbres, rochers et gisements apparaissent via la même
scène et le même peuplement. Les armes et poses utilisent les mécanismes
réseau existants. Les tirs, dégâts et décès sont résolus par le serveur.
Dans l’Open World Lab, le serveur réapparaît le joueur à son point assigné
sur Terrain3D après 5 secondes, avec tous ses points de vie et le même
équipement (arme, chargeur et réserve). La protection de 3 secondes s’arrête
à la première attaque confirmée. Pendant la mort, l’avatar est masqué et la
caméra locale reste active avec le compte à rebours. L’Arena garde ses
propres règles de réapparition et de réapprovisionnement.

Les haches, pioches, dégâts sur les ressources, grumes, fragments et
l’inventaire de récolte restent jouables en solo via
`res://labs/world_lab_v02/world_lab_v02.tscn`. Le multijoueur charge leurs
états initiaux et ne lance pas les contrôleurs solo. Leur autorité serveur
et leur réplication demanderaient un chantier distinct.

Les retours de recette à conserver pour plus tard sont la chute et le
roulement des troncs, la rupture des branches, les particules de feuilles
et d’aiguilles, les proportions du pin trapu, la lisibilité du HUD, la
découpe intégrale et le transport des grumes.

## Positions du blockout PvP

Les coordonnées sont X / Z en mètres. Les structures et leurs collisions
sont construites à partir des mêmes données Terrain3D sur le serveur et
les clients. Les modules viennent de l’Arena ou reprennent ses matériaux
et ses volumes physiques.

| Position | X / Z | Accès |
|---|---|---|
| Dépôt nord | 36 / −18 | Deux rampes, un tremplin, intérieur traversant |
| Avant-poste de la clairière | 34 / 36 | Deux conteneurs et chemins de contournement |
| Bunker | 36 / 46 | Deux ouvertures opposées et un accès au toit par rampe |
| Tour de guet ouest | −21 / 46 | Une rampe et deux tremplins |
| Belvédère est | 72 / 39 | Une rampe et un tremplin |

Onze couvertures balisent les trajets. Un écran masque la ligne directe
entre les deux apparitions. Le sniper réseau existant est disponible dès le
départ avec la touche **3**. Sa lunette est à ×4 et sa portée configurée
reste de 140 m. Le duel de recette entre le dépôt et le belvédère a
confirmé un impact à 66,8 m et le maintien des munitions après réapparition.
