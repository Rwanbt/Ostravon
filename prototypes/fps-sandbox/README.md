# FPS Sandbox

FPS Sandbox est un projet de FPS MMORPG sandbox futuriste et persistant destiné à être développé en open source. À terme, il doit réunir exploration, PvP, PvE, économie, construction et simulation de civilisation.

## Version 0.1.1

Cette version pose les fondations du projet et introduit **Movement Lab**, une carte de test de 100 × 100 m.

## Ouvrir le projet

1. Importer `project.godot` dans **Godot 4.7.2** avec le moteur de rendu **Forward+**.
2. Appuyer sur **F5** pour ouvrir le menu principal, ou ouvrir un laboratoire et appuyer sur **F6**.
3. Ouvrir `labs/movement_lab/movement_lab.tscn` pour modifier la carte. Chaque zone a son propre groupe dans l'arbre de scène. Les primitives CSG portent aussi leurs collisions.

Une unité Godot représente un mètre. La grille trace des lignes tous les mètres et accentue les lignes tous les dix mètres.

## Marchand V0.1 — World Lab

Ouvrir `res://labs/world_lab_v02/world_lab_v02.tscn` puis **F6**. Le marchand est
à l'intérieur du refuge, à (50, 48) ; viser le PNJ et appuyer sur **E** ouvre le
comptoir, **Échap** le ferme. Le solde de départ est de 250 crédits.
Les prix, le stock et les limites se modifient dans
`systems/merchant/merchant_catalog.json`, sans toucher au code. Le commerce est
solo uniquement ; la carte multijoueur n'instancie pas le marchand. Voir
[spécification, tests et limites](docs/MERCHANT_V01.md).

## Réticules et viseurs

Dans **Paramètres → Réticules et viseurs**, modifiez les couches à distance, la mêlée et les optiques, ou appliquez un profil prédéfini. Le panneau est partagé entre le menu principal, la pause et le laboratoire réseau. Voir le [guide et les résultats de qualification](crosshairs.md).

## Balistique et physique expérimentales — Movement / Gunplay Lab

Le laboratoire combiné reste l'unique environnement solo de développement.
Depuis le menu solo, ouvrir F1, activer **Projectiles simulés (solo)**, puis
utiliser la catégorie **Balistique & physique**. Le hitscan reste le défaut
historique et permet de comparer sans régression de l'ancien mode. Un traceur
court et temporaire suit le segment validé, sans créer un projectile logique. Le lancement
avec `-- --projectiles` active la simulation directement.

### Vol et outils de diagnostic

- Les ressources indépendantes `systems/ballistics/pistol_gameplay.tres` et
  `smg_gameplay.tres` sont des profils fictifs de gameplay, pas des données
  d'armes réelles. La gravité terrestre de référence est commune (9,81 m/s²).
  La définition du vol est isolée de la portée hitscan et de la courbe de dégâts.
- F1 modifie le profil de l'arme sélectionnée pour les prochains tirs uniquement ;
  les ressources d'origine et projectiles déjà émis ne changent pas. Le bouton
  de réinitialisation restaure le profil d'origine. Ces réglages ne persistent pas.
- Le départ consomme la munition et déclenche les effets immédiatement ; le
  moteur calcule le déplacement et les collisions à chaque tick, puis applique
  les dégâts une seule fois lors de l'impact. Aucun `RigidBody3D` par projectile.
- L'historique est borné. **Rejouer le dernier vol (3 s)** visualise la trajectoire
  enregistrée en violet, sans ralentir la simulation, créer de projectile ou
  recalculer une collision. F4 affiche les projectiles actifs, le pic, le temps de
  vol, les requêtes/tick, le P95/P99 CPU du simulateur et le sol. T efface les
  statistiques et les vols en cours.
- F1 : boutons **Pas de tir long** / **Pas de tir court** pour rejoindre les
  deux zones. Le pas de tir long ajoute des repères longitudinaux à 100, 150,
  200 et 250 m ; la limite de vol du profil sélectionné peut être plus courte.

### Physique du monde

Vingt panneaux solides sont disposés sur les bords du pas de tir. Ils portent
un identifiant, un `PhysicsMaterial` (friction/restitution), un matériau de rendu
(roughness/metallic), une famille sonore et une échelle d'effet. Les coefficients
sont des choix de gameplay et non des mesures de laboratoire. Le parcours de sols
est accessible par le côté opposé au pas de tir longue distance : béton, glace,
sable, neige, caoutchouc, gravier, herbe, boue, sol humide, eau. Le contrôleur solo
utilise des coefficients de traction et de vitesse séparés de la friction Jolt.
Les pas sont déclenchés par les contacts du cycle d’animation (deux par cycle), avec des enregistrements
par matériau, sélection de variantes sans répétition lorsque disponibles et
variation de niveau selon la posture. Les impacts et tirs utilisent également
des clips enregistrés. Voir `assets/audio/CREDITS.md` pour les sources et licences.

Le parcours contient aussi trois objets rigides, une caisse à intégrité de jeu
séparée des points de vie des personnages, une zone d'eau peu profonde avec un
objet flottant et une zone de gravité réduite commune à Godot et aux projectiles
logiques. F1 permet de réinitialiser les objets. Les effets d'impact utilisent
un pool borné de huit impacts simultanés et 32 marques temporaires (6 s), sur
surfaces statiques seulement. Ces objets et zones sont des démonstrations solo,
pas encore des systèmes de monde persistant. Le personnage allongé flotte localement ; il peut se relever. L'eau n'est
un prototype de nage locale, pas une simulation hydrodynamique ; la caisse n'utilise pas de fragments
physiques et n'influe pas sur les statistiques de PvP.

### Multijoueur expérimental

Dans l'Arena Lab, cocher **Hôte : projectiles serveur expérimentaux** avant de
cliquer sur Héberger. Pour un serveur dédié local :

```bash
godot --headless --path . -- --server --network-projectiles --port=7000
```

Les clients se connectent normalement ; le serveur choisit le mode. Le départ
et le résultat terminal sont des événements fiables distincts. Le client
extrapole uniquement une représentation visuelle à partir du départ confirmé,
puis la retire à la réception de l'impact ou de l'expiration. Il n'applique
aucun dégât. Les identifiants de projectile et de vie écartent les doublons et
les événements d'une ancienne vie. Le mode historique reste le défaut.

**Limites actuelles :** pas de prédiction avant l'accusé de réception du départ,
pas de compensation de latence par historique de positions, pas de physique de
sols/eau/objets persistants en réseau, pas de prévision de chute dans le réticule,
pas de destruction structurelle. La zone de gravité réduite est délimitée au sol et F4 affiche la gravité
actuelle et la flottaison. Les zones de gravité sont échantillonnées par
tick et non intégrées à la frontière exacte. Les collisions sont balayées sur
les positions des corps disponibles au tick, pas sur leur mouvement continu.
Les tests de charge sont locaux (headless), pas des benchmarks du serveur OVH.

### Validation

Depuis la racine du prototype :

```bash
godot --headless --path . --fixed-fps 60 --script res://tests/projectile_lab_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/world_physics_lab_test.gd
./tests/run_arena_network_probe.sh --godot "$(command -v godot)" --projectiles
./tests/run_arena_network_probe.sh --godot "$(command -v godot)" --projectiles --rtt 100 --jitter 8 --loss 5
./tests/run_all.sh "$(command -v godot)"
# Contrôle du signal audio sans sortie haut-parleur :
godot --headless --path . --audio-driver Dummy --script res://tests/recorded_audio_render_probe.gd
# Référence d'atténuation et panoramique des sons 3D distants :
godot --headless --path . --audio-driver Dummy --script res://tests/spatial_audio_baseline_probe.gd
# Comparaison du signal acoustique dégagé / masqué :
godot --headless --path . --audio-driver Dummy --script res://tests/acoustic_occlusion_render_probe.gd
# Réflexions directionnelles, délais courts/longs et équivalence du direct :
godot --headless --path . --audio-driver Dummy --script res://tests/acoustic_reflection_render_probe.gd
# Comparaison porte ouverte / fermée, sans réflexion spéculaire :
godot --headless --path . --audio-driver Dummy --script res://tests/acoustic_indirect_render_probe.gd
# Absorption spectrale et diffusion des réflexions selon la surface :
godot --headless --path . --audio-driver Dummy --script res://tests/acoustic_material_render_probe.gd
# Champ tardif et décroissance selon l'ouverture et les matériaux :
godot --headless --path . --audio-driver Dummy --script res://tests/acoustic_late_field_render_probe.gd
# Profilage A/B avec sources distinctes et auditeur mobile :
godot --headless --path . --fixed-fps 60 --script res://tests/acoustic_cache_load_probe.gd
# Recette du laboratoire acoustique (capture réelle du mix) :
godot --headless --path . --audio-driver Dummy --script res://tests/acoustic_lab_render_probe.gd
godot --headless --path . --audio-driver Dummy --script res://tests/acoustic_dry_equivalence_probe.gd
```

Les mêmes scénarios sont déclarés dans `tests/scenarios.txt` pour le lanceur
PowerShell. Voir `docs/adr/0006-lab-projectile-foundations.md` et le rapport de
validation pour les décisions, mesures et limites.

## Arsenal P0.6.4.1

**F5** lance le Movement Lab et le Gunplay Lab en solo. Pour un duel, ouvrir `res://network/multiplayer_lab.tscn` avec **F6** et saisir les informations de connexion. Les commandes PowerShell de la section P0.6.1 restent valables. Utiliser la même version du prototype sur les deux postes.

**1** équipe le pistolet, **2** le P90, **0** range l’arme, **clic droit** vise et **R** recharge. La molette passe à l’arme suivante ou précédente : un geste de molette, quelle que soit son amplitude, ne change d’arme qu’une fois. Le pistolet tire une fois par appui. Maintenir le clic gauche avec le P90 lance une rafale. Le P90 expérimental dispose de 30 cartouches, d’une cadence de 750 tirs/min, de 16 points de dégâts de base et d’un rechargement de 2 s. Les deux armes gardent leur chargeur et leur réserve lors d’un changement. Changer d’arme interrompt le rechargement en cours. Les déplacements compatibles continuent pendant le rechargement.

Le dégainage et le regainage sont animés et propres à chaque arme : le pistolet descend en 0,22 s et remonte en 0,40 s, le P90 en 0,26 s et 0,46 s, le sniper en 0,32 s et 0,55 s. Un changement d’arme enchaîne la descente de l’arme rangée et la montée de la nouvelle. **La détente est verrouillée pendant la montée** : l’arme ne peut pas tirer avant d’être en position, et le verrou dure exactement le temps de dégainage de l’arme concernée. Ces durées se règlent par arme dans les ressources `systems/gunplay/*_config.tres`.

Le recul de visée déplace la direction des tirs en solo et sur le serveur. Il s’accumule pendant une rafale, décroît progressivement et peut être compensé à la souris. La dispersion se calcule séparément autour de cette direction. Le recul visuel de l’arme et les effets de caméra ne déterminent pas le rayon serveur. En solo, sélectionner une arme puis ouvrir **F1** pour régler sa sensibilité ADS et son recul. Les réglages sont enregistrés séparément. F2 bascule entre FPS et vue épaule en solo et en duel. Le réticule indique le point accessible depuis l’arme et tient compte des couvertures proches. En ADS FPS, le P90 affiche un point rouge. Le marqueur de touche signale un impact ayant infligé des dégâts. Un stock réellement vide est indiqué par « 0 / 0 · Épuisé ».

Pour vérifier l’arsenal à trois processus depuis la racine du prototype, avec `$Godot` pointant vers l’exécutable console :

```powershell
./tests/run_arena_network_probe.ps1 -Godot $Godot -Port 17640 -Arsenal
```

## Network Lab P0.6.3

Ouvrir `res://network/multiplayer_lab.tscn` avec **F6**. Lancer un serveur et deux clients avec les commandes de P0.6.1 ci-dessous. En mode hôte, le joueur local partage déjà la simulation serveur. Chez un client, la prédiction est activée par défaut. Pour comparer à l’ancienne présentation, désactiver **Prédiction et interpolation réseau** avant de rejoindre, ou passer `--legacy-network`.

La simulation réutilise le contrôleur FPS à 60 Hz. Le client garde au plus 128 entrées et états prédits, compare la dernière commande confirmée et rejoue au plus 32 commandes par correction. Le décalage visuel de la caméra se dissipe séparément de la correction physique. Le cache interne des contacts de Jolt ne peut pas être restitué exactement. Les joueurs distants avancent dans un tampon de 12 instantanés au maximum, avec un retard de présentation nominal de 100 ms pour absorber les variations de livraison. L’arme, les dégâts et les munitions restent sous autorité serveur.

Dans le menu, choisir un **RTT ajouté au client** de 0, 30, 60, 100 ou 150 ms. La moitié du délai est ajoutée dans chaque sens, avec le jitter sélectionné par sens. La perte s’applique aux commandes de mouvement et aux instantanés. Les actions fiables et confirmations de tir subissent le délai en conservant leur ordre. Les actions d’arme et les appuis sur C disposent d’une copie fiable de la commande de mouvement associée. Le serveur revient à une entrée neutre après 425 ms sans commande fraîche. Le menu hôte joue directement sur le serveur. Régler la simulation sur chaque client qui doit être affecté. En ligne de commande, ajouter par exemple `--lab-rtt=100 --lab-jitter=8 --lab-loss=5` après `--`.

**F4** affiche les FPS, le RTT natif ENet, l’écho d’une commande via un instantané, la fréquence de simulation et l’intervalle entre instantanés. Le RTT natif exclut le délai artificiel. Le client prédit affiche aussi le nombre de commandes en attente, les corrections et la profondeur du dernier rejeu.

Pour l’essai humain, comparer la marche, le sprint, la glissade avec **C**, les inversions et les rampes avec puis sans prédiction. Ouvrir F4 pendant un duel, puis essayer 100 et 150 ms. Utiliser le même plafond d’images par seconde sur chaque instance, par exemple `--max-fps 120` avant le séparateur `--` des commandes de lancement.

```powershell
./tests/run_arena_network_probe.ps1 -Godot $Godot -Port 17410 -Feel -LabRtt 100 -Jitter 8 -Loss 5
./tests/run_arena_network_probe.ps1 -Godot $Godot -Port 17411 -Duel -LabRtt 100 -Jitter 8 -Loss 5
```

## Duel Arena Lab P0.6.2

Ouvrir `res://network/multiplayer_lab.tscn` et appuyer sur **F6**. Héberger une partie ou rejoindre le serveur avec le menu. Les commandes PowerShell de la section suivante s’appliquent aussi à cette version. **F5** lance toujours les laboratoires solo.

Chaque joueur apparaît avec le pistolet équipé. **Clic gauche** tire, **clic droit** vise, **R** recharge, **0** range et **1** équipe. Le HUD indique la santé, les munitions, les éliminations et les morts. Les spawns donnent 100 PV et 2 s de protection, retirée dès qu’un tir part. La réapparition rend la santé et l’équipement après 3 s. Ces trois valeurs sont réglables dans l’inspecteur du nœud serveur `Session` de la scène multijoueur.

Le serveur valide chaque action d’arme avec le système de pistolet existant et effectue ses propres requêtes de collision. Les volumes corporels suivent la hauteur de la capsule et les impacts utilisent les multiplicateurs et la courbe de distance du pistolet. Les clients reçoivent les états de l’arme et les événements de tir confirmés avec leur numéro et le tick serveur. Le rechargement suit son minuteur logique. Les confirmations de commande et l’intervalle lissé des instantanés figurent dans le diagnostic.

**Validation locale** depuis la racine du prototype avec `$Godot` pointant vers l’exécutable console.

```powershell
./tests/run_arena_network_probe.ps1 -Godot $Godot -Port 17064 -Duel
```

Les volumes de collision réseau sont des approximations des zones corporelles. Les tirs sont résolus dans l’état courant du serveur. La prédiction, la réconciliation et le rewind serveur avancé restent pour une passe ultérieure. F1, le parkour et les postures avancées restent disponibles en solo.

## Arena Lab multijoueur P0.6.1

Ouvrir `res://network/multiplayer_lab.tscn` et appuyer sur **F6**. Le menu permet de saisir un pseudo, d’héberger une partie à deux ou de rejoindre un hôte par adresse IP et port UDP. **Échap** ouvre le menu pour reprendre ou se déconnecter. Le menu donne aussi accès aux laboratoires solo. **F5** lance toujours le Movement Lab.

Pour un serveur dédié et deux clients, placer le chemin de Godot dans `$Godot` dans trois terminaux PowerShell ouverts à la racine du prototype, puis exécuter une ligne par terminal.

```powershell
& $Godot --headless --path . res://network/multiplayer_lab.tscn -- --server --port=7000
& $Godot --path . res://network/multiplayer_lab.tscn -- --join=127.0.0.1 --port=7000 --name=Alpha
& $Godot --path . res://network/multiplayer_lab.tscn -- --join=127.0.0.1 --port=7000 --name=Bravo
```

La même arène sert aux vues solo et réseau. Le serveur attribue les spawns, utilise le contrôleur existant pour la simulation physique et confirme les dernières commandes prises en compte dans des instantanés à 20 Hz. Les clients envoient la direction, le regard horizontal et les boutons. Ils interpolent les positions reçues. Le diagnostic indique le rôle, l’identifiant, les joueurs connectés et le délai entre commande et confirmation quand un client reçoit les deux.

La session réseau utilise les valeurs de déplacement du serveur. Marche, sprint, accroupissement et glissade avec **C** sont pris en charge. Le saut volontaire, le rampement, le parkour, F1 et le combat restent accessibles dans les laboratoires solo. La prédiction locale, la réconciliation et l’historique de rejeu sont reportés.

En solo, le rechargement peut démarrer en marche, en sprint ou accroupi, depuis une posture au sol stable. Il se poursuit pendant le saut, la réception, la glissade et les changements de posture ou de caméra. Maintenir la visée pendant ce temps réactive l’ADS à la fin. Un tir volontaire peut interrompre le rechargement s’il reste des munitions dans le chargeur. Le rangement et les actions de parkour l’interrompent aussi. Les munitions ne sont transférées qu’à la fin du minuteur.

Reproduire les tests réseau locaux avec `./tests/run_arena_network_probe.ps1 -Godot $Godot`. Ajouter `-HostMode` pour tester un hôte jouable et un client.

## Arena Lab P0.5

Ouvrir **res://labs/arena_lab/arena_lab.tscn** dans l’éditeur Godot puis appuyer sur **F6** pour parcourir l’arène en solo. F5 lance toujours le Movement Lab, qui contient le Gunplay Lab.

Le site industriel de 40 × 30 m comporte deux spawns protégés, une cour centrale, un entrepôt à plusieurs entrées, deux voies latérales et un toit praticable à 3,2 m desservi par deux rampes. La disposition est symétrique par rotation de 180°. Les repères cyan et ocre signalent les spawns. Le test solo démarre à l’ouest. Pour partir de l’autre côté, sélectionner la scène racine et régler **Solo Spawn** sur le Marker3D `Spawns/East`. Les deux repères sont aussi repérables via le groupe `arena_spawn`.

**1** équipe le pistolet existant, le clic gauche tire et le clic droit vise. **C** sert à s’accroupir ou glisser, **Espace** à sauter ou franchir et **F1** ouvre les réglages existants.

Le test headless s’exécute avec `godot --headless --path . --fixed-fps 60 --script res://tests/arena_lab_test.gd`. Il vérifie les collisions, les spawns, les parcours, le franchissement et le tir. L’équilibrage en duel reste à mesurer à deux.

## Réticule et poses de combat P0.4.7.2.1

Le réticule dynamique affiche le demi-angle de dispersion effectif, projeté selon le FOV et la résolution de la caméra. Il réagit aux changements de posture, à la vitesse réelle et aux tirs successifs, puis se resserre avec la récupération de la précision. Il s’affiche à la hanche en FPS et en troisième personne, y compris en visée épaule. En ADS FPS, il s’estompe pour dégager la hausse et le guidon. **F1 → Combat en mouvement** permet de le désactiver. Il est activé par défaut et la préférence déjà enregistrée est conservée.

En glissade, allongé et en rampant, la présentation en troisième personne conserve la posture du tronc et utilise une correction des deux bras pour suivre les prises de l’arme. Les clips actuels servent de base à ces poses.

## Gunplay dynamique P0.4.7.2

Le tir semi-automatique et la visée restent disponibles en marche/course, en sprint, accroupi, en glissade, allongé et en l’air. Se coucher, se relever, franchir, se hisser et recharger mobilisent les mains et interrompent le tir et la visée. Le rechargement démarre en marche, en sprint ou accroupi, depuis une posture au sol stable. Les bras et l’arme restent visibles en FPS pendant le rampement.

**F1 → Combat en mouvement** règle la dispersion, le recul, le balancement et la stabilité de la visée pour chaque posture. La vitesse horizontale réelle influence aussi ces quatre valeurs. La transition est progressive. Le cône de dispersion agit sur les impacts et peut s’élargir aux tirs successifs. Le diagnostic optionnel affiche le demi-angle du cône et les valeurs effectives. **D** désigne la dispersion, **R** le recul, **B** le balancement et **S** la stabilité. Le réticule dynamique affiche l’ouverture du cône à l’écran et peut être désactivé.

## Viewmodel et réactivité P0.4.7.1

La visée FPS aligne la hausse et le guidon sur le centre de la caméra en position debout et accroupie. Le point central s’efface pendant la transition vers les organes de visée. En troisième personne, la caméra se rapproche par-dessus l’épaule et l’arme suit l’inclinaison du regard.

Un nouvel appui volontaire dans les **100 ms** qui précèdent la disponibilité de l’arme peut être mémorisé. Maintenir le bouton produit toujours un seul tir. Le rangement, l’ouverture de F1, la perte de focus, un rechargement ou une posture incompatible annulent l’appui en attente. Un appui frais à la sortie du sprint peut partir dès que la posture le permet.

**F1 → Visée et sensations** présente les réglages de transition, de recul et de balancement. **Calibration avancée** ouvre les réglages de position et d’orientation de l’arme, des mains et de distance entre l’œil et la hausse. Les repères de calibration et le diagnostic des refus de tir sont facultatifs. Orange indique la hausse, cyan le guidon, jaune le départ du tir, rouge la prise principale et vert la main d’appui. **Rétablir les réglages du tir** conserve les réglages de déplacement.

## Immersion FPS P0.4.7

Équiper le pistolet avec **1** active la vue hybride. Les avant-bras et l’arme suivent la caméra tandis que le bas du mannequin suit la locomotion. Regarder vers le sol permet de voir le corps. **0** range le pistolet et restaure la vue précédente. **F2** affiche le mannequin entier en troisième personne et **Maj+F2** conserve le mode corps expérimental sans arme.

L’arme s’abaisse en sprint, en glissade et pendant un saut. La visée reste centrée en marchant et en position accroupie. La vue FPS retire les parties susceptibles d’entrer dans la caméra pendant la position allongée, le franchissement et le hissage. Un rechargement en cours continue lors du passage en troisième personne.

Dans **F1 → Visée et sensations**, les réglages existants ajustent le recul, le balancement et la vitesse de visée. Les nouveaux réglages déplacent séparément l’arme à la hanche et les avant-bras, et dosent les effets visuels et sonores. La position de l’arme revient vers le centre en visée. Les réglages sont enregistrés avec le profil local et se restaurent avec **Rétablir les réglages du tir**.

## Gunplay Lab P0.4.6

Le stand prolonge le bord ouest du Movement Lab, à hauteur des panneaux **Gunplay Lab**. Il comporte des cibles à 5, 15, 30 et 50 m depuis la ligne, trois mannequins et une zone avec des couvertures pour tirer en mouvement.

| Commande | Action |
| --- | --- |
| **1** / **0** | Équiper / ranger le pistolet |
| **Clic gauche** | Tirer une fois par pression |
| **Clic droit** | Maintenir pour viser |
| **R** | Recharger depuis la réserve |
| **F2** | Basculer entre première et troisième personne |
| **F4** | Afficher ou masquer le bilan et la courbe de dégâts |
| **T** | Remettre à zéro le bilan quand il est affiché |

**F1** ajoute les catégories **Arme**, **Visée et sensations**, **Dégâts** et **Mannequins**. Les réglages s’appliquent en direct, sont sauvegardés avec le profil local et se réinitialisent via **Rétablir les réglages du tir**. Le mode **Par cible** garde le parcours propre à chaque mannequin. Le mode de visualisation des hitboxes se trouve dans **Mannequins**. La bascule **Munitions infinies** de la barre du panneau est **activée par défaut** dans le Movement Lab et le Gunplay Lab. Elle rend la réserve inépuisable sans toucher au chargeur : il se vide et se recharge normalement, avec le même minuteur et le même transfert. Elle vaut pour toutes les armes du laboratoire ; la décocher revient aux munitions limitées pour la session, et elle se réarme au prochain chargement du lab.

Les dégâts de référence sont de 25 au torse et 50 à la tête à courte distance, pour une cible à 100 PV. La décroissance part de 15 m et atteint 50 % à 50 m. Le temps d’élimination mesure l’intervalle entre le premier impact et le dernier impact sur la cible. Le DPS de session est calculé à partir du premier tir. Les valeurs sont expérimentales. Les crédits et les clips sont détaillés dans la documentation. [Sources du personnage et du pistolet](docs/CHARACTER_ASSETS.md)

## Prototype P0.4.5.2

Pendant une glissade, appuyer dans la direction opposée freine dans l’axe du déplacement et peut terminer la glissade avant son échéance. Sans commande, la friction et la pente déterminent l’inertie. En marche et en sprint, une commande opposée raccourcit aussi l’arrêt.

Le freinage supplémentaire se règle dans **F1 → Déplacements** pour la marche et le sprint (12 m/s² par défaut) et dans **F1 → Glissade** (15 m/s² par défaut). Le freinage dépend de la part de la commande opposée à la vitesse. Les deux valeurs sont enregistrées avec le profil local.

## Personnage et caméras

**F2** bascule entre les vues à la première et à la troisième personne. **Maj+F2** active ou désactive la vue expérimentale du corps. Le bas du corps est visible en regardant vers les pieds. Il est masqué pendant certaines postures pour garder la vue dégagée.

Le mannequin masculin provisoire utilise les animations in-place Quaternius. Le contrôleur FPS conserve la capsule et pilote seul le déplacement. Les clips de rampement et de franchissement sont retargetés. **F3** compare les deux styles de saut. [Sources et licences du personnage](docs/CHARACTER_ASSETS.md)

## Déplacements

Depuis le menu principal, Movement Lab place le personnage à son point d’apparition et active sa caméra. Utiliser ZQSD en AZERTY ou WASD en QWERTY (mêmes touches physiques) pour se déplacer, la souris pour regarder, Maj pour sprinter, Espace pour sauter et C pour s’accroupir. Échap ouvre la pause ; « Reprendre » ou Échap recapture la souris sans tirer. Un Alt+Tab ouvre aussi la pause, pour que le retour en jeu ne déclenche ni tir ni déplacement.

Pendant le sprint, appuyer sur **C** pour glisser. Relâcher puis presser de nouveau **C** pendant la glissade l’annule. Pour recommencer, relâcher **C**, retrouver une posture compatible et la vitesse nécessaire, puis appuyer à nouveau. **Maj** peut rester enfoncée. Maintenir **C** ne déclenche aucune action répétée. **Ctrl** bascule la position allongée si la place le permet. Cette touche se configure dans l’InputMap avec l’action `toggle_prone`. Sauter, sprinter ou s’accroupir en sort aussi : **Espace**, **Maj** ou **C** déclenchent le redressement, et **C** maintenu laisse le personnage accroupi. Le lab comporte une piste plane avec un mur d’arrêt, deux pentes et deux tunnels de rampement.

**X** déclenche aussi la roulade d’esquive, disponible dans tous les modes — Movement Lab, Arena Lab et multijoueur — et sur la manette avec **LB**. Elle part d’une posture debout, accroupie ou glissée, et même en l’air : la direction est figée au départ, la roulade couvre une distance fixe puis rend le contrôle après un court délai. Une roulade entrée debout ou depuis une glissade plonge ; entrée accroupie, elle reste au sol. La trajectoire fait partie de l’état de mouvement répliqué : le serveur rejoue la même roulade que le client. Franchir un tremplin de l’Arena Lab en glissade ou en roulade décolle comme à pied, en conservant l’élan.

Une jauge d’**Endurance** apparaît en bas à gauche de l’ATH, au-dessus des points de vie. Le sprint la vide progressivement ; la roulade, l’entrée en glissade et le saut prélèvent un coût fixe, la roulade étant la plus chère. La barre se remplit après un court délai sans effort. Vidée, elle verrouille le sprint, la roulade, la glissade et le saut jusqu’à ce qu’elle ait récupéré environ un tiers. La jauge et les coûts sont partagés par le serveur : un sprint refusé côté client est refusé côté serveur. Les réserves et le budget sont restaurés à chaque réapparition.

En avançant vers un obstacle, appuyer une fois sur **Espace**. Le jeu tente de franchir un obstacle étroit ou de se hisser sur une plateforme assez profonde. Si aucun passage sûr n’est possible, Espace déclenche le saut habituel lorsque la posture le permet. Le parcours **Vault Course** se trouve au nord du Movement Lab. Le nouveau parcours **Parkour Course**, à l’est, enchaîne saut, franchissement et hissage et comporte des cas de refus.

Par défaut, le franchissement accepte les obstacles entre 0,40 et 1,10 m de haut et jusqu’à 0,80 m de profondeur. La durée de base est de 0,45 s et s’adapte à la géométrie et à la vitesse d’approche. La vitesse avant restituée à la sortie est de 75 %. Le hissage accepte un dessus stable à partir de 0,95 m, jusqu’à 2 m par défaut, avec au moins 1,10 m de profondeur. Une fois sur la plateforme, relâcher le déplacement permet de rester dessus.

La détection commune et les paramètres des deux actions sont dans **F1 → Déplacements**. Le cadrage se règle dans **Caméra et immersion** et peut être neutralisé. Le format de sauvegarde reste compatible avec les profils existants.

Le panneau **F1** propose quatre profils expérimentaux — Original P0.2, Dynamique, Réaliste et Ostravon Hybrid — ainsi qu'un profil personnalisé. Les réglages sont répartis entre **Déplacements**, **Postures**, **Glissade**, **Caméra et immersion** et **Animations**. Les boutons « Glissade : P0.3 » et « Glissade : P0.3.1 » chargent les deux variantes pour une comparaison directe, et « Immersion neutre » désactive les effets de caméra ajoutés. « Réinitialiser » restaure P0.2, la glissade P0.3 et une immersion neutre. Les profils prédéfinis conservent les réglages avancés courants. La hauteur et la longueur configurées de la capsule allongée s'appliquent à la prochaine entrée dans cette posture.

La variante expérimentale P0.3.1 de la glissade se déclenche dès 4,8 m/s, dure au plus 2 s, décélère de 3 m/s² et conserve 30 % du contrôle directionnel. Une courte mémoire de 0,15 s retient la commande d'accroupissement : un appui sur C juste avant d'atteindre le seuil déclenche encore la glissade. La variante P0.3 reste disponible telle quelle pour la comparaison.

Les réglages et le dernier profil utilisé sont enregistrés localement dans `user://movement_settings.json`. Les fichiers de version 1 restent lisibles. Un nouvel enregistrement utilise la version 2.

Après avoir placé l’exécutable console Godot 4.7.2 dans le `PATH` sous le nom `godot`, lancer ces commandes depuis la racine du projet. Sous Windows, `godot` peut aussi être remplacé par le chemin vers l’exécutable console.

```powershell
godot --headless --path . --editor --import
godot --headless --path . --fixed-fps 60 --script res://tests/fps_controller_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/fps_feel_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/advanced_movement_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/p031_movement_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/vaulting_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/parkour_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/character_animation_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/slide_rearm_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/animation_tuning_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/ground_control_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/gunplay_lab_test.gd
```

Le test termine avec le code 1 si une vérification échoue. La prise en main au clavier et à la souris ainsi que les sensations de déplacement se valident en jeu.

Sous Linux (et sous Windows avec Git Bash), `tests/run_all.sh` importe le projet, lance toutes les suites, la cadence d’image à 144 Hz et les sondes réseau, puis affiche le total. `--skip-network` limite l’exécution aux suites headless.

```bash
tests/run_all.sh /chemin/vers/godot
tests/run_arena_network_probe.sh --godot /chemin/vers/godot --parity --rtt 100 --jitter 8 --loss 5
```

## Démo autonome

Le jeu démarre sur le menu principal : Movement Lab et Gunplay Lab, Arena Lab en solo, Multijoueur, Paramètres et Quitter. Échap ouvre la pause dans les laboratoires, F11 bascule le plein écran, F4 affiche le diagnostic.

`tools/build_exports.sh /chemin/vers/godot [server|linux|windows|clients|all] [--release]` produit, à partir du commit courant, dans `build/fps-sandbox/` : l'archive du serveur dédié (`Linux Server`, `.tar.gz`) et celles des clients `Linux Client` et `Windows Client` (`.zip`). Chaque archive contient `BUILD_INFO.txt` et `SHA256SUMS`. Les modèles d'export Godot 4.7.2 doivent être installés. La version vient du fichier `VERSION`, que `tools/check_version.sh` compare à `project.godot` ; le commit est inscrit dans le paquet au moment du build.

Serveur dédié exporté : `ostravon-server.x86_64 --headless -- --server`. Le port, le canal et l'identifiant de release se lisent dans `OSTRAVON_PORT`, `OSTRAVON_CHANNEL` et `OSTRAVON_RELEASE`, ou dans `--port=`, `--channel=` et `--release=` (prioritaires). Le serveur refuse un client d'une autre version et journalise toutes les 10 s le temps de calcul par tick (`TICK_STATS` P50/P95/P99, budgets 12 ms et 16,67 ms). `--probe hôte:port` vérifie un serveur sans prendre de place de joueur et sort avec 0 (sain, même version) ou 1. Déploiement : `infrastructure/README.md`.

## Organisation

| Dossier | Rôle |
| --- | --- |
| `player/` | Contrôleur et représentation locale du joueur |
| `world/` | Scènes et données du monde de jeu |
| `labs/` | Cartes de test isolées, dont Movement Lab |
| `systems/` | Systèmes de jeu partagés |
| `network/` | Code de communication et de réplication |
| `assets/` | Ressources réutilisables |
| `ui/` | Interfaces en jeu : ATH, menus et diagnostic |
| `tests/` | Tests du projet |
| `tools/` | Scripts de build et d’export |
| `docs/` | Documentation et feuille de route |

Voir [la feuille de route](docs/ROADMAP.md) et [l’historique des versions](CHANGELOG.md).

### Recette du parcours aquatique et des cibles réactives

Depuis le parcours des sols, longer le quai jusqu'au panneau **PISCINE**,
ou utiliser le bouton Piscine de F1 → Balistique & physique.
La piscine de 20 × 10 m descend par une rampe à 2,6 m : ZQSD/WASD pour
se déplacer, C maintenu pour plonger, Espace pour remonter, X pour flotter
allongé puis revenir à la nage active. Sortir par la rampe. F4 indique
le matériau sous les pieds, la nage (profondeur de la base du corps) et la flottaison.
Le corps utilise une capsule horizontale inclinée selon la nage et un mouvement
procédural des bras et jambes : cycle de crawl alterné, trajectoires des mains,
cinématique inverse des coudes, doigts ouverts et chevilles en extension.
À l'arrêt, les bras passent à un mouvement de sustentation. Les armes sont
indisponibles dans l’eau profonde.
Ce contrôle reste solo et expérimental, sans animation de production, respiration,
oxygène, courant ni réplication réseau.

Les quatre cibles sphériques du pas de tir court disparaissent dès un impact
avec dégâts, puis réapparaissent après 1,5 s. T (réinitialisation des statistiques)
les réactive aussi. Les personnages et les sphères utilisent des sons d'impact
distincts enregistrés, sans bip synthétique de confirmation. Le terrain et le
quai principal sont classés béton ; huit pas isolés d’un enregistrement de bottes
sur béton sont la banque active. Voir `assets/audio/CREDITS.md`.


### Calibration audio et sprint

**F1 → Audio** : huit bus séparés (pas, tirs, impacts personnages, cibles,
décor, rechargement, manipulations, mêlée), avec réglages en dB de -48 à +6
(+12 pour les tirs),
lecture de test et audition de chaque clip par banque et index. La valeur de
l'événement et la correction de banque sont distinctes du trim. Les bus
alimentent Effects, avec limiteur de sécurité à -1 dB ; Master et Effects
restent les préférences générales. Enregistrer/charger localement dans
`user://lab_audio_mix.cfg`, ou copier/coller le profil JSON entre collaborateurs.
Le réglage de référence réduit les pas de 4 dB au niveau du bus et place
les tirs à +6 dB, avec une réserve commune de 7 dB sur les événements.
Les anciens profils conservent leurs trims ; Défauts charge la nouvelle référence. Le niveau de base est calculé par la même fonction
pour les tirs, manipulations et mêlée locaux ou distants, l'audition et les autres événements.
Le réglage spatial reste distinct du trim : le plafond proche suit le gain de l’événement. Les tirs locaux restent non positionnels. Le limiteur reste actif pour les superpositions.
Aucune valeur n'est validée comme mixage final. La sonde `recorded_audio_render_probe.gd` vérifie les signaux
et les huit routes de mixage avec le pilote Dummy. Elle mesure notamment les voix de présentation
réellement configurées par les tirs, manipulations et mêlée. La sonde
`spatial_audio_baseline_probe.gd` mesure la décroissance et le panoramique
des tirs d'un autre avatar. Les profils expérimentaux (voir `systems/gunplay/lab_spatial_audio.gd`)
limitent les tirs distants à 250 m, les impacts à 40/80/100 m, les pas du lab
et rechargements à 25 m, la mêlée à 20 m et les manipulations à 15 m.
Les banques et trims existants ne changent pas. Les pas réseau ne sont
pas introduits dans ce lot. L'occlusion expérimentale des sons distants
de combat et des impacts est activée par défaut : premier obstacle solide,
profil par matériau et lissage temporel. **F1 → Audio → Occlusion acoustique
(A/B)** la désactive pour la session du laboratoire sans modifier les trims.
Comparer les impacts derrière un obstacle et les sons distants en duel.
Le tir local conserve un direct centré (lecteur 3D à panoramique nul,
niveau compensé) et les pas locaux sont inchangés. **Réflexions précoces
(A/B)** ajoute les premiers rebonds des tirs, déterminés par la géométrie
réelle des parois, avec retard PCM relatif et direction du dernier rebond.
**Contournements acoustiques (A/B)** ajoute une contribution par
un passage libre autour de l'obstacle direct, avec perte et passe-bas
selon l'angle. **Matériaux et diffusion (A/B)** applique aux réflexions
une perte spectrale selon le matériau et redistribue une partie de leur
énergie vers un autre point de surface vérifié. Métal et tissu donnent ainsi
des réponses différentes, sans changer les banques ni le mixeur. Cinq bus
passe-bas natifs alimentent Gunshots, puis Effects. Deux chemins indirects
au total par tir (spéculaire, diffus ou contournement), 24 voix et au plus
82 rayons indirects par tick (48 réflexions + 34 contournements). Le direct
est conservé si le budget est saturé. Désactiver les matériaux conserve
les rebonds spéculaires historiques. **Réverbération et rebonds multiples
(A/B)** est désactivée par défaut pendant la recette : elle recherche
des trajets à deux rebonds, estime la fuite et l'absorption, et alimente
un retour tardif wet-only dont le DSP approxime les rebonds supérieurs.
Activée, elle ajoute jusqu'à 36 rayons par tick (118 indirects au total)
et un retour par tir dans le même pool de 24 voix. Les queues décroissent
naturellement. La bascule ne modifie pas les trims.
**Cache acoustique (A/B)** (activé par défaut) partage les rayons
identiques dans un tick et conserve douze variantes de PCM retardé ;
aucune géométrie n'est conservée entre deux ticks. En surcharge,
le service privilégie les tirs estimés les plus audibles, sans
écarter leur signal direct. Les requêtes d'occlusion directe sont
limitées à 96 par tick et viewport ; en surcharge, les nouveaux
sons directs démarrent sans occlusion connue et sont corrigés
à la reprise. **Actualiser le diagnostic acoustique** affiche
les compteurs, le PCM retenu et les temps du service indirect.

Le menu principal propose **Laboratoire acoustique** (A3.7) :
neuf environnements contrôlés, huit modes A/B, sept clips de tir fixes,
distance/direction, parois, matériaux et portes modifiables selon la
scène. Aucun son automatique ; mesures du bus Effects et relevé JSON.
La [procédure de recette](../../docs/runbooks/acoustic-calibration.md)
précise les comparaisons et les limites, notamment l'écoute humaine,
les déplacements FPS et les tests en charge Windows/Linux.
Les sept imports de tirs sont PCM sans compression ; les fichiers
WAV sources restent identiques. Les valeurs sont expérimentales.
La réverbération tardive reste expérimentale : ni mesure de RT60 ni
simulation quantitative de diffraction ou d'épaisseur. La sonde
`acoustic_occlusion_render_probe.gd` mesure la différence à distance fixe.
Pour reproduire la comparaison, ajouter `-- --legacy` à la commande
de la sonde spatiale. Les valeurs sont à valider à l'écoute.

**F1 → Déplacements** : régler Sprint sans arme (m/s) et Sprint armé
(multiplicateur 0,60–1,00, défaut 0,75). Le sprint armé affiche aussi sa vitesse
calculée. Avec une référence de 7,5 m/s, il donne 5,625 m/s arme en main.
Les profils sauvegardent ces paramètres ; F4 indique l'état de l'arme et la
vitesse cible. Ranger avec 0 (configuration par défaut) pendant le sprint.
Le multiplicateur reste local au lab et n'est pas répliqué en réseau.
Le test `lab_audio_mobility_test.gd` contrôle contacts, vitesse, orientation
et transitions de nage, ainsi que l'indépendance et le partage du mixeur.
