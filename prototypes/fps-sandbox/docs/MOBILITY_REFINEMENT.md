# Mobilité, rechargement et inclinaison — V2

## Calibration et commandes

Le saut conserve une impulsion initiale de 4,5 m/s. La gravité d’ascension vaut ×1,10, celle de descente ×1,80. Les chutes ordinaires, les tremplins et les plongeons ont leur propre origine balistique ; une chute hors d’un saut n’hérite pas de la gravité renforcée. Les mesures sur terrain plat à 60 Hz sont 0,950 s / 1,071 m avec les deux multiplicateurs à 1, contre 0,767 s / 0,977 m avec les nouveaux défauts.

La recharge démarre ou continue pendant saut, chute, sprint, glissade, roulade, rampement et nage. Les actions nécessitant les deux mains sur un obstacle (franchissement/hissage) l’interrompent. Le tir, la visée, la mêlée et le changement d’arme conservent leurs propres règles. En nage de laboratoire, la vitesse horizontale est multipliée par 0,60 pendant la recharge (2,10 → 1,26 m/s), sans changer la commande de profondeur.

Endurance armée 100 points, arme rangée 200 points, mêmes dépenses. Le ratio, l’épuisement et le délai sont conservés lors d’un changement d’équipement ; aucun remplissage gratuit. Régénération initiale : 24 points/s, seuil de reprise 30 % de la capacité effective.

Paramètres → Jouabilité → Roulade et inclinaison : rotation immersive active par défaut ; le mode confort conserve le suivi vertical de la tête. Les commandes d’inclinaison sont assignables : gauche, droite, contextuelle et changement d’épaule. Mode partagé par défaut : appui court sur Q physique / croix directionnelle haut de la manette = changement d’épaule ; appui long 250 ms = inclinaison du côté choisi. Maintien/bascule, durée d’appui, automatisation (désactivée par défaut), condition de déclenchement, direction, distance et délai sont réglables. Les actions explicites restent prioritaires.

L’inclinaison débute avec un angle maximal de 15°, un décalage de 0,25 m et des transitions 0,15/0,12 s. Les balayages de collision limitent son amplitude, et le tir conserve les contrôles de couverture existants. L’origine physique de la visée et les zones de dégâts suivent le mouvement ; le roulis de caméra reste une préférence locale.

## F1 et réseau

F1 des laboratoires propose 29 nouvelles valeurs de calibration réparties entre Déplacements, Roulade, Endurance, Inclinaison et Nage, avec mesures courantes, reset des nouveaux paramètres par catégorie, copie JSON et persistance existante des profils. Le mode de rotation et les commandes personnelles restent dans les préférences, indépendamment des valeurs physiques. L’arène réseau n’instancie pas le F1 des laboratoires : le serveur valide l’intention signée et calcule les limites physiques. Le nouveau contrat de commande et d’état de mouvement est incompatible avec les anciennes versions ; VERSION et project.godot passent à 0.6.4.4. Aucun déploiement n’est effectué ici.

## Validation et limites

Les suites headless incluent les nouvelles mesures de saut, le bonus d’endurance et les changements répétés d’équipement, la conservation des munitions pendant roulade/nage, le suivi de tête, les gestes d’inclinaison, la collision contre mur, la couverture et l’état réseau. La nage reste une fonctionnalité du laboratoire de physique local : les scènes réseau ne contiennent pas de zone aquatique et le contrat réseau ne réplique pas encore son enveloppe/sa flottabilité. Une validation visuelle humaine des animations de recharge combinées à la nage et aux roulades et un essai à la manette physique restent nécessaires ; ces poses combinent les clips existants, sans nouveau clip dédié.
