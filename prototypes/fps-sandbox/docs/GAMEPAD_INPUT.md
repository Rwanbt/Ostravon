# Réglages manette

## Caméra et déplacement

La zone morte intérieure ignore la dérive au repos. La zone extérieure détermine à partir de quelle déviation le stick atteint toute sa vitesse. La courbe règle la finesse des mouvements près du centre. Le stick de déplacement utilise sa propre zone morte.

La vitesse maximale et les multiplicateurs horizontal (X) et vertical (Y) sont indépendants hors visée et en visée (ADS). Un multiplicateur de 1 conserve la vitesse de base ; 0,5 la divise par deux sur l’axe concerné.

Dans **Manette → Déplacement**, le sprint au stick est optionnel. Une fois activé, il demande le sprint quand le stick de déplacement est poussé vers l’avant au seuil réglé (75 % par défaut, de 35 à 100 %). Le bouton reste actif et les conditions habituelles du sprint continuent de s’appliquer.

L’accélération fait monter progressivement la vitesse après une déviation du stick. Le boost ajoute un surcroît de vitesse seulement si le stick reste au-delà du seuil pendant le délai configuré. Un multiplicateur de boost de 1 le désactive. Les deux temporisations sont réinitialisées en recentrant le stick ou en quittant le contrôle de la caméra.

Les valeurs ajoutées sont neutres par défaut : un ancien profil conserve ses réglages et son comportement. Le boost et l’accélération ne suivent aucune cible et ne constituent pas une aide à la visée.

## Assignations et combos

Dans **Paramètres → Manette**, le style des glyphes peut suivre la manette détectée ou être forcé sur Xbox ou PlayStation. Les noms accessibles restent disponibles à côté des symboles.

Les glyphes sont des fichiers SVG dans `ui/glyphs`, lus par le jeu puis rasterisés à la taille physique de la fenêtre : ils restent nets quand le canevas est étiré. Pour les modifier, éditer le fichier SVG concerné ; aucun code ne contient leur dessin. Un export doit inclure ce dossier comme fichiers non-ressource.

Pour ajouter un combo, choisir son action dans l’éditeur et lancer la capture. Sur une seule manette, maintenir les modificateurs dans l’ordre souhaité, puis appuyer sur le déclencheur final. **Start** enregistre ; **Select** ou **Échap** annule. Le combo s’ajoute à l’assignation simple sans la remplacer. Si le déclencheur appartient déjà à une autre action, l’éditeur nomme le conflit avant de demander une confirmation : en l’acceptant, les deux actions peuvent se déclencher.

## Inclinaisons de la manette

Une action peut être assignée au roulis gauche ou droit d’une manette à capteurs. Tenir la manette devant soi, l’incliner au-delà du seuil enfonce l’action assignée ; la ramener au repos la relâche. C’est l’équivalent d’un bouton maintenu : les assignations simples et les combos restent actifs. Pour se pencher seulement le temps du geste, choisir « Maintenir » pour l’activation de l’inclinaison du personnage, puis assigner « Se pencher à gauche » et « Se pencher à droite ».

Le point neutre est appris pendant environ une demi-seconde à la connexion de la manette, puis conservé pour la session : il suit la prise en main du joueur. Le seuil d’entrée est de 22°, le relâchement à 12°, ce qui évite tout battement autour de la valeur. « Inverser gauche et droite » correspond à un geste opposé ou à une manette dont le capteur est monté dans l’autre sens.

Le roulis est lu sur l’accéléromètre (`Input.get_joy_gravity`), pas sur le gyroscope : il ne dérive donc pas et ne demande pas de calibration. Les capteurs ne sont activés que lorsqu’une action est assignée et qu’une manette compatible est branchée, puis désactivés à la mise en pause, à la perte de focus ou à la fermeture, pour ne pas vider la batterie. Après une pause, une capture de combo ou une perte de focus, l’action reste relâchée jusqu’au retour de la manette au neutre : rouvrir le jeu avec la manette encore inclinée ne déclenche rien.

Matériel : sur ordinateur, essayer une DualSense ou une DualShock 4, d’abord en USB. La disponibilité dépend des capteurs exposés par le pilote. La Xbox Elite 2 testée via XInput n’en expose pas ; Android n’expose pas ces capteurs de manette dans Godot. L’API Godot des capteurs de manette est encore marquée expérimentale en 4.7. Steam Input peut présenter une DualSense comme une manette Xbox virtuelle sans capteurs : tester hors Steam Input. Recette : brancher une manette à capteurs, vérifier que la page Manette affiche « capteurs actifs » après avoir assigné une action, incliner à gauche puis à droite, revenir au repos, mettre en pause et reprendre avec la manette inclinée, puis vérifier qu’aucune action ne reste enfoncée.
