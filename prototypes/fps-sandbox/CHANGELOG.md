# Historique des versions

## En cours — Stabilisation P0.7-alpha

- **Validation humaine Quickbar/radial V0.1** : 11 critères OK, 1 à améliorer (aspect visuel et lisibilité), 0 KO, 3 non testés (déplacement d'un raccourci, retrait d'un raccourci, essais manette), ergonomie 8/10. La Quickbar universelle, les emplacements multi-objets et le radial sont validés fonctionnellement au clavier et à la souris. Les améliorations esthétiques sont reportées : taille/contraste des libellés du radial, lisibilité de la Quickbar compacte, icône sniper dédiée, labels 3D visibles derrière le radial. Aucune nouvelle fonctionnalité dans cette mission de sécurisation.

- **Quickbar multi-objets et radial V0.1** : chaque case contient désormais une liste ordonnée de références (instances du sac et emplacements `GunplayWeapon`), un objet mémorisé et l'index associé. Ajout sans remplacement par Ctrl + glisser-déposer ou par le flux manette Y → A, retrait individuel au clic droit, vidage au Maj + clic droit, réorganisation par le bouton RÉORDONNER, défilement avec bouclage et mémorisation au relâchement. Le menu radial à neuf segments et centre « mains libres » s'ouvre au clic molette maintenu ou LB, se cible à la souris ou au stick droit, défile à la molette ou à la croix, valide au relâchement et s'annule par Échap/B. Aperçu, mémoire et équipement restent trois états distincts ; la caméra est figée, les tirs/frappes neutralisés et le monde continue. Conflits résolus : clic molette retiré de la mêlée (V/R3 conservés), LB retiré de la roulade (X conservé), croix ←/→ et molette consommées seulement radial ouvert. Voir `docs/INVENTORY_V2.md`, `tests/quickbar_multi_test.gd` et `tests/radial_menu_test.gd`.

- **Quickbar universelle V0.3** : les neuf cases acceptent tous les objets, accessibles par les touches 1 à 9 ; le comportement dépend de l'objet et non du numéro de case. La cause du blocage d'équipement est corrigée : après un glisser-déposer, la surbrillance suivait la dernière assignation et le premier appui sur la touche rangeait les mains au lieu d'équiper. L'équipement suit désormais l'identité réelle de l'instance, un outil équipé reste équipé quand son raccourci se déplace, les armes du Sandbox sont déplaçables entre les cases, les objets non équipables sont sélectionnables sans consommation, et un clic droit retire un raccourci sans détruire l'objet. Voir `docs/INVENTORY_V2.md` et `tests/quickbar_universal_test.gd`.

- **Survie primitive V0.3 — intégration des assets validés (World Lab, prototype local)** : les modèles livrés par l'Asset Factory remplacent les placeholders de la boucle (`branche`, `faisceau de fibres`, `corde`, `hache`, `pioche`, `plante à fibres`, les trois états du buisson ligneux, `établi`, `arc`, `flèche` et pile de flèches) avec leurs icônes PNG. Le buisson ligneux devient la source principale de branches : deux coups de poing le font passer à l'état partiel (deux branches), deux autres à l'état épuisé (une branche), sans déplacement ni collision résiduelle ; la régénération existe dans les données mais reste désactivée. Les arbres adultes ne cèdent plus de branches à mains nues et restent réservés à la hache. Des branches mortes au sol permettent de démarrer sans frapper un buisson. La plante à fibres remplace les sphères et fournit les faisceaux existants. La hache primitive est intégrée à 0,72 m par mise à l'échelle au chargement, sans modifier le GLB source. Le craft existant affiche les vraies icônes, les quantités possédées/nécessaires et le poste requis. Voir [spécification et recette](docs/PRIMITIVE_SURVIVAL.md) et [contrats d'intégration](docs/PRIMITIVE_ASSET_CONTRACTS.md).

- **Correctif recette V0.3 — raccourci de fabrication** : F8 arrêtait la scène dans l'éditeur Godot et fermait la fenêtre de jeu. Le panneau utilise désormais l'action InputMap remappable `toggle_crafting`, liée à **K** par défaut ; Tab reste l'inventaire. HUD, aide et documentation actualisés, ouverture/fermeture/restitution des contrôles retestées, et audit des autres raccourcis F1/F9/F10/F11 effectué.

- **Survie primitive — lots A et B V0.1/V0.2 (World Lab, prototype local)** : profil `first_playable` configurable (sac vide, 12 000 g, aucun crédit, aucun outil), placeholders de branches, quatorze pierres libres et six bosquets de fibres, fabrication générique data-driven (recettes, postes, durées) avec transaction atomique sur l'inventaire existant, panneau F8 et entrée dédiée `world_lab_v02_first_playable.tscn`. La sandbox et la carte multijoueur restent inchangées. La récolte de branches sur les arbres décrite dans cette entrée est remplacée par l'intégration V0.3 ci-dessus.

- **Survie primitive V0.2 — correctifs et ergonomie** : le profil First Playable désactive réellement les armes à feu et leurs munitions (`disable_firearms`, HUD sans emplacement d'arme, touches de tirage refusées) tout en conservant la mêlée pour le coup de poing ; l'animation de mêlée existante sert de frappe à mains nues et la branche se détache au contact du poing (`strike_contact`) ; le panneau F8 devient un catalogue visuel avec icônes, ingrédients possédés/nécessaires, poste requis, détails, quantité par lot, fermeture et restitution fiables des contrôles ; quantités de ressources augmentées et configurables (24 branches, 14 pierres, 24 fibres par cycle) ; indépendance de plusieurs arbres abattus et débités simultanément vérifiée par `timber_independence_test`. Contrats d'import et étude des arbres récoltables à la demande : [PRIMITIVE_ASSET_CONTRACTS.md](docs/PRIMITIVE_ASSET_CONTRACTS.md), [HARVESTABLE_TREES.md](docs/HARVESTABLE_TREES.md).

- **Marchand V0.1 (World Lab, prototype local)** : PNJ fixe dans le refuge existant, réutilisant le mannequin et son animation `Idle`, ouvert avec **E**. Comptoir cohérent avec l'inventaire V2 : sac du joueur, catalogue, soldes, prix unitaires, stock, quantités, aperçu et messages. Catalogue externe `systems/merchant/merchant_catalog.json` (8 objets, 250 crédits de départ, 5 000 en caisse). Transactions atomiques sur l'inventaire existant : fonds, stock, quantité, capacité et poids vérifiés, transfert et règlement uniques, refus sans effet. Commerce solo uniquement ; la carte multijoueur ne contient pas le marchand. Voir [spécification, tests et limites](docs/MERCHANT_V01.md).

- **Inclinaisons manette** : une action peut être assignée au roulis gauche ou droit d’une manette à capteurs (DualSense, DualShock 4, manettes Pro). Le point neutre est appris à la prise en main, l’activation reste maintenue tant que la manette est inclinée, et un retour au neutre est exigé après une pause ou une perte de focus. Les capteurs ne sont activés que lorsqu’une assignation existe, et les manettes Xbox, sans accéléromètre, sont signalées dans la page Manette. Voir [commandes et réglages](docs/GAMEPAD_INPUT.md).

- **Manette** : réglage indépendant des axes à la hanche et en visée, zones mortes séparées, accélération et boost facultatifs. Les assignations affichent des glyphes Xbox ou PlayStation et acceptent des combinaisons configurables. Les menus joueur et l’inventaire disposent de parcours à la manette ; le clavier à l’écran couvre notamment la saisie dans le salon multijoueur. Voir [commandes et réglages](docs/GAMEPAD_INPUT.md).

- **Mobilité V2 (0.6.4.4, en développement)** : saut plus court, rechargement indépendant de la posture, bonus d’endurance sans arme, suivi de tête et roulade immersive réglable, inclinaison physique manuelle/contextuelle/automatique avec état réseau et calibration F1. Voir [spécification et limites](docs/MOBILITY_REFINEMENT.md).

- **Roulade dans tous les modes** : la roulade n’existait que dans le Movement Lab, par un opt-in de scène, car son état ne passait pas le contrat de mouvement réseau. La direction figée, le temps restant, les indicateurs de plongeon et le délai de récupération rejoignent l’état répliqué, et l’appui voyage dans la commande de mouvement. Arena Lab et multijoueur la proposent donc aussi. Le serveur et la prédiction client rejouent la même roulade que le client ; un refus local reste un refus serveur.

- **Tremplins en glissade et en roulade** : un tremplin ne se déclenchait qu’à pied, la glissade et la roulade réécrivant la vitesse horizontale à chaque tick. Les deux postures de déplacement au sol franchissent maintenant la colonne du tremplin, rendent la main à la trajectoire balistique et conservent l’élan acquis.

- **Molette de changement d’arme** : un geste de molette émet une rafale de crans, et chaque cran changeait d’arme. Avec deux armes portées, une rafale d’amplitude paire ramenait sur l’arme de départ. La rafale ne sélectionne plus qu’une fois par geste ; un appui d’épaule de manette reste immédiat et non fusionné.

- **Dégainage et regainage réglables par arme** : le changement d’arme durait 0,31 s au total et l’arme rangée disparaissait instantanément. Chaque arme porte désormais ses propres durées de descente et de montée, doublées pour le pistolet (0,22 s + 0,40 s), plus lentes pour le P90 (0,26 s + 0,46 s) et le sniper (0,32 s + 0,55 s). L’arme descend visiblement avant de disparaître et remonte sur toute la durée du dégainage ; le clip de manipulation est étiré sur la même durée. La détente est verrouillée pendant la montée (`FireStatus.DRAWING`) : un changement d’arme, un dégainage ou une réapparition empêchent de tirer avant que l’arme soit en position, et cette durée est répliquée pour que le client ne puisse pas tirer avant le corps autoritaire.

- **Jauge d’endurance** : première passe d’un budget partagé par les capacités de déplacement. Le sprint vide la barre en continu ; la roulade (28), l’entrée en glissade (18) et le saut (12) prélèvent un coût fixe. La barre se remplit après 0,65 s de calme et verrouille les quatre capacités jusqu’à 30 points après une vidange complète. Jauge en bas à gauche de l’ATH, restaurée au respawn, et état répliqué : le serveur rejoue la même dépense et la même récupération que le client.

- **Réticules et viseurs** (#55) : couches indépendantes, mêlée et optiques, aperçu interactif et profils partageables dans les paramètres. Ostravon Precision devient le défaut d’usine avec les dimensions validées en jeu ; l’ancien réglage F1 explicite est repris dans les préférences v4. Cinq variantes de marqueurs de touche sont personnalisables et prévisualisables.

- **Recette acoustique A3.7** : laboratoire dédié accessible au menu, neuf géométries visibles, huit modes d'isolement, sept échantillons fixes, mesures stéréo et export JSON. Test scène et capture réelle Dummy/Forward+ ; grille de recette humaine ouverte, aucun nouveau réglage d'équilibrage.

- **Cache et optimisation A3.6** : mémorisation exacte des rayons dans un tick, LRU de douze PCM retardés, priorité aux événements audibles, 96 rayons d'occlusion directe par tick/viewport, diagnostics et bypass F1. Budget saturé : correction d'occlusion différée, son direct préservé. Benchmarks synthétiques et rendu Dummy ; profilage en jeu et recette humaine restent ouverts.

- **Réverbération et rebonds multiples A3.5 expérimentaux** : estimation géométrique de trajets à deux rebonds, fuite par ouvertures et absorption de surface ; retour tardif wet-only choisi parmi trois DSP natifs. Opt-in F1 Audio, queues naturelles, budget commun de 24 voix et 118 rayons indirects par tick. Écoute humaine et coût réel encore ouverts.

- **Absorption et diffusion A3.4 expérimentales** : 23 profils acoustiques, partage borné de l'énergie spéculaire/diffuse, seconde direction issue d'une surface validée, cinq passe-bas natifs communs aux chemins indirects de tir. Bypass matériaux F1 indépendant, trims préservés, plafond de 82 rayons indirects par tick. Suppression du cache de copies PCM filtrées d'A3.3 ; champ tardif et calibration humaine encore ouverts.

- **Contournements A3.3 expérimentaux** : trajet indirect en deux segments vérifiés autour des obstacles et par ouvertures, perte/filtrage selon le virage, retard relatif PCM et direction du passage. Bypass F1 indépendant, budget commun avec réflexions, cache PCM borné. Tests mur fini, porte ouverte/fermée/réouverte et capture Dummy ; diffraction approchée, pas de propagation générale.

- **Réflexions précoces A3.1–A3.2** : trajets spéculaires validés sur surfaces finies, rendu directionnel des tirs locaux et observés avec le même échantillon et retard relatif PCM. Pool partagé borné, bypass distinct F1, direct préservé en cas de saturation. Sept imports de tir PCM sans changement des WAV sources ; diffraction, champ diffus et recette restent à faire.

- **Occlusion A2 expérimentale** : première obstruction du trajet sonore, perte et filtre par matériau, lissage temporel, requêtes physiques bornées pour les voix de combat distantes et impacts. Bascule A/B dans F1 Audio, sans changement des huit trims. Tests de géométrie et capture Dummy à distance fixe ; pas de réverbération, ni de propagation avancée.

- **Spatialisation A1 expérimentale** : profils 3D par catégorie, tirs distants jusqu’à 250 m, plafond proche relatif au gain, profils réappliqués aux impacts recyclés. Mesures Dummy A/B avec panoramique et marge +6 dB, banques et mix conservés. Recette humaine ouverte ; occlusion et réverbération non implémentées.

- **Réserve audio effective** : tirs, manipulations et mêlée utilisaient directement leur niveau de base sans la réserve commune de 7 dB. Le chemin de présentation local et distant applique désormais le calcul partagé ; test de régression des voix et sonde Dummy utilisant les voix réelles. Sonde de référence de distance et de panoramique des tirs observés, sans changement du modèle spatial.

- **Retours de recette** : sprint sans arme et multiplicateur armé dans F1 Déplacements et profils persistants, vitesse cible dans F4 ; crawl procédural avec trajectoires des mains et cinématique inverse des coudes, doigts ouverts, pieds en extension ; référence tirs +6 dB, plafond +12 dB et réserve commune de 7 dB. Banque béton inchangée. Validation humaine de la nage et du mixage encore ouverte.

- **Recette audio et mobilité** : pas synchronisés aux contacts du cycle d’animation, huit pas de bottes sur béton CC0, mixeur F1 avec huit bus, audition individuelle, profil JSON partageable et limiteur de sécurité ; sprint armé configurable, capsule de nage horizontale et inclinable avec mouvements procéduraux des membres. 125 clips documentés.
- **Recette audio et piscine** : matériau lu sous les pieds à chaque tick, sons de pas de sol dur, impacts corporels et métalliques distincts, cibles sphériques réactives avec réapparition et reset, piscine de 20 × 10 m et profondeur 2,6 m avec rampe et nage solo expérimentale. 117 clips redistribuables avec provenance.
- **Recette physique et audio** : suppression des surfaces coplanaires du laboratoire, traceurs hitscan bornés, flottabilité du personnage allongé, zone de gravité visible et agrandie, sons enregistrés par matériau et arme (103 clips CC0/CC BY, crédits inclus). Tests ciblés sur géométrie, saut, flottabilité, ressources audio et traceurs.
- **Balistique et physique expérimentales** : profils de vol indépendants, relecture visuelle sans resimulation, pas de tir 100–250 m, diagnostics de charge, 20 surfaces solides et parcours de sols, sons de pas, intégrité de caisse, objets rigides, flottabilité et zone de gravité. Pool d'impacts et marques temporaires. Mode projectiles serveur optionnel avec événements distincts et extrapolation visuelle client. Tests de simulation, physique du monde et réseau normal/dégradé ; hitscan par défaut conservé.

- **Serveur dédié et exploitation** (#23) : preset `Linux Server`, et presets clients renommés `Linux Client` et `Windows Client`. Le fichier `VERSION` devient la source unique de version, et le commit est inscrit dans le build. Le serveur refuse proprement un client d'une autre version (ou un joueur de trop) avant de lui attribuer une place. `--probe hôte:port` sert de vérification de santé sans place de joueur. Le port, le canal et la release se règlent par l'environnement ou la ligne de commande. Les statistiques `TICK_STATS` (P50/P95/P99) sont journalisées toutes les 10 s, et le serveur dédié vide sa sortie à chaque ligne pour le journal systemd.
- La sonde réseau `basic` attend le déplacement du joueur distant au lieu de l'échantillonner une seule fois ; elle échouait sur les runners GitHub (#24).
- **Lanceurs de tests** : `run_all.sh` et le nouveau `run_all.ps1` lisent une seule liste `tests/scenarios.txt`, échouent sur une erreur d’import, une suite sans résumé ou un dépassement de délai, isolent `user://` par suite et conservent les journaux dans `build/test-logs/<commit>-<heure>`. Un auto-test injecte un échec, une suite muette et un blocage avant de lancer les vraies suites. `run_all.ps1` n’a pas encore été exécuté sous Windows.
- `tools/build_exports.sh … --release` refuse un arbre de travail modifié.
- La sonde réseau `--arsenal` échouait 10 fois sur 10 : elle vérifiait l’arme distante une image après le changement, avant la fin de la descente visuelle.
- **Préférences** : sensibilité, sensibilité en visée, champ de vision et caméra au lancement quittent la calibration F1 (format 3, reprise automatique des anciennes valeurs). Elles s’appliquent aussi aux avatars réseau, hôte comme client, et survivent au respawn. Les modes d’affichage ne sont enregistrés qu’après confirmation ; F11 bascule pour la session. Les valeurs non finies ou mal typées reviennent au défaut. Les curseurs n’écrivent plus le fichier à chaque pas.
- **Réseau** : le serveur simule au plus une commande par tick de son horloge (réserve de rattrapage de 15 ticks) ; un client qui inondait obtenait 3× la vitesse. Un client en pause ne déplace plus son avatar, et un appui d’âge inconnu après une coupure n’est plus rejoué.
- **Entrées** : les aides et invites affichent les touches actives. « Aide au ciblage » est retirée : elle ralentissait le stick de 14 % sans tenir compte des cibles. Vibration, volumes Interface et Musique et vitesse « lunette » sont retirés tant qu’ils n’ont pas d’effet.
- **Gunplay** : les touches 1/2 et l’action réseau d’équipement ne changent plus d’arme pendant un franchissement ou un hissage. Une matrice teste tir, rechargement, mêlée et changement d’arme dans huit états, avec le bilan des munitions.
- **Postures** : la position allongée ne se quitte plus uniquement avec **X**. **Espace**, un nouvel appui sur **Maj** ou sur **C** lancent le redressement, et **C** maintenu laisse le personnage accroupi. Sauter depuis la position allongée redresse sans décoller. Un sprint déjà maintenu avant de se coucher ne relève pas le personnage : il faut relâcher puis rappuyer.
- **Rechargement** : il peut démarrer en sprint, en plus de la marche et de l’accroupissement ; il conserve ensuite son minuteur comme avant.
- **Munitions infinies** : une bascule dans la barre du panneau F1 rend la réserve inépuisable sans supprimer le rechargement — le chargeur se vide, refuse le tir à vide, se recharge avec le même minuteur et ne prélève rien. Elle est active par défaut au chargement du Movement Lab et du Gunplay Lab, s’applique à toutes les armes du laboratoire pour la session et peut être décochée. L’ancien réglage de la catégorie Arme, qui dispensait aussi de recharger, est retiré.

## En cours — Ergonomie et transitions

- Affectations manette et clavier/souris séparées. La réinitialisation de la manette conserve les touches clavier/souris et ne crée plus d’onglet parasite. Le menu Paramètres est opaque et organisé par catégories.
- Le corps à corps anime le bras gauche, même arme rangée et même si le coup manque. En réseau, la confirmation du coup ne réutilise plus le compteur des tirs.
- En première personne, le poing suit un arc de préparation, frappe et retour. L’arme s’efface légèrement pendant le geste et la main gauche se refond dans sa prise. Aucun changement de portée, de dégâts ni de cadence.
- La reprise du sprint se fond dans la fin de l’atterrissage et de la sortie de glissade debout, sans modifier la physique ni la sortie accroupie.

## P0.6.4.6 — Manette remappable, mêlée visible, fondus obéissants

- **Manette remappable** : boutons et axes se capturent depuis l’onglet Commandes, avec un libellé lisible (« A / Croix », « Gâchette droite », « Stick droit X + »). Un conflit échange les liaisons comme au clavier. Start ouvre la pause via l’action `pause`, elle aussi remappable.
- **Correction d’une perte de liaisons** : l’enregistrement ne conservait que le premier événement d’une action, si bien que recharger les préférences supprimait la gâchette de `fire` ou la touche de `sprint`. Toutes les liaisons sont désormais stockées et restaurées.
- **Corps à corps visible** : le coup joue une pose de viewmodel dédiée de 0,32 s, avec une confirmation sonore à l’impact et rien dans le vide. Aucune armature ne fournit de clip de mêlée, la pose est donc portée par le haut du corps existant.
- **Fondus réellement réglables** : tous les types de transition passent par le plafond F1 (`animation_fade`) ; le décollage et la sortie de glissade contournaient le réglage.
- Le sous-agent d’animation a invalidé sa propre mesure de gain (3,2×) : le code correspondant réappliquait un seek chaque tick et aggravait l’écart des pieds (1,22 m contre 0,08 m). Il a été retiré.

## P0.6.4.5 — Manette, molette et corps à corps

- Changement d’arme à la molette (haut : arme suivante, bas : précédente, avec bouclage) et au bouton manette RB, en solo comme en multijoueur : les actions `NEXT_WEAPON`/`PREVIOUS_WEAPON` passent par le même canal que les touches 1/2, avec la même politique de refus (parkour, mains occupées).
- Corps à corps sur clic molette, V et clic stick droit : trace en cône de 1,9 m devant la vue, ignore dispersion et munitions, 42 dégâts, 0,65 s de récupération. Il émet un résultat même dans le vide, pour que l’animation puisse jouer un coup manqué.
- Commandes manette : stick gauche en déplacement, stick droit en visée analogique (taux), RT tirer, LB sprint, A sauter, B accroupir/glisser, X recharger, Start pause, RB arme suivante.
- Nouvel onglet **Manette** dans les paramètres : aide au ciblage (désactivée/standard/renforcée), zone morte interne et externe, courbe de réponse, vitesse de visée par étage (hanche/visée/lunette), inversion X/Y, vibration, et restauration par défaut. Tout est persisté dans `preferences.json`.
- Les fondus d’animation sont gradués par type de transition (décollage, atterrissage, posture, cycle), le plafond restant réglable depuis F1. Un test verrouille que la pose dessinée reste à moins de 0,48 m de la phase commandée pendant un balayage de vitesse.
- Limite connue et documentée : la phase du cycle redémarre à zéro lors d’un passage marche→trot (environ un demi-cycle). `AnimationNodeTransition` force le nouveau clip à la position 0 et ignore les seeks de ses entrées pendant le fondu ; le corriger demande un banc de cycles synchronisés (`AnimationNodeSync`), traité séparément.

## P0.6.4.4 — Saut en glissade et atterrissage en course

- Sauter pendant une glissade ne la subit plus : l’appui déclenche le saut au tick suivant, le personnage se relève et conserve son élan. La vitesse de sortie est plafonnée (`slide_jump_speed_cap`, 7,5 m/s), comme `slideMaxJumpSpeed` du modèle de mouvement de référence, pour que la glissade ne devienne pas un boost de vitesse. Réglable et désactivable par `slide_jump_enabled`.
- L’atterrissage joue enfin son clip. La vitesse de descente était écrasée par le mouvement résiduel du premier tick au sol, sous le seuil de 1,5 m/s : aucun clip `Jump_Land`/`Land_Soft` ne se déclenchait. Le pic de descente est maintenant mémorisé pendant tout le vol.
- Une réception en course reprend la course avec le clip d’atterrissage. Une sortie de glissade encore active ne prend plus le pas sur l’atterrissage, ce qui supprimait le rebond « debout en glissant ».
- Le bloc du menu principal est centré quelle que soit la taille de la fenêtre, au lieu d’être ancré à 96 px du bord gauche.

## P0.6.4.3 — Menus centrés

- Le panneau des paramètres et celui de la pause restent centrés à toute taille de fenêtre. Ils grandissaient depuis leur coin supérieur gauche : le preset de centrage était appliqué sans direction de croissance, ce qui les pinçait en haut à gauche et laissait des colonnes hors écran.
- Chaque onglet des paramètres défile dans sa propre zone au lieu de se replier sur une hauteur nulle : la page de l’onglet s’étirait sur la hauteur de ses lignes et laissait le contenu collé sous le titre. Le contenu défile verticalement et ne déborde plus horizontalement.
- Le panneau des paramètres demande 720 × 520 px, avec une colonne de libellés et une valeur de curseur réglées pour tenir côte à côte dès 1280 px de large.

## P0.6.4.2 — Stabilisation de la démo jouable

- Menu principal, pause (Échap), paramètres joueur et retour au menu, en solo comme en multijoueur. Le jeu exporté démarre sur le menu et atteint tous les laboratoires sans l’éditeur.
- Paramètres persistants dans `user://preferences.json` : mode d’affichage avec retour automatique sans confirmation, résolution, VSync, limite d’images, échelle de rendu, MSAA, volumes par bus (général, effets, interface, musique), inversion de l’axe vertical. La sensibilité et le champ de vision restent enregistrés avec les réglages F1, sans double source.
- Remappage des commandes avec échange en cas de conflit et retour aux valeurs par défaut. Les touches sont liées par position physique : ZQSD en AZERTY et WASD en QWERTY sans doublons, et la touche 1/& sélectionne bien le pistolet en AZERTY. Actions génériques `fire`, `aim`, `reload`, `weapon_slot_1`, `weapon_slot_2`, `holster_weapon` ; F11 bascule le plein écran.
- Caméra interpolée entre les ticks physiques : avance régulière à 144 Hz, aucune latence de visée, pas de rebond dans les escaliers.
- Parité solo/réseau : saut, franchissement, hissage et position allongée en multijoueur, prédits par le client, confirmés par le serveur et visibles chez l’adversaire.
- Le serveur simule chaque commande une seule fois et dans l’ordre. Chaque paquet répète les huit dernières commandes et un trou plus long est rempli par la dernière commande connue. Les instantanés n’envoient l’état de prédiction qu’à son propriétaire et restent sous le MTU.
- ATH joueur ancré aux bords (arme, munitions, rechargement, santé et réapparition en duel). Les informations techniques passent sous F4.
- Sons des armes des autres joueurs spatialisés, polyphonie des rafales, origine logique du tir configurable par arme.
- Lanceurs bash des tests (`tests/run_all.sh`, `tests/run_arena_network_probe.sh`), exports Windows et Linux versionnés (`tools/build_exports.sh`) avec sommes SHA-256. Deux nouvelles suites : cadence d’image et parité réseau. Correction d’une course entre clients dans la sonde Feel.

## P0.6.4.1 — Correctifs de l’arsenal

- Alignement des tirs et du réticule en vue épaule pour les deux armes, avec obstruction vérifiée depuis l’arme côté serveur.
- Point rouge du P90 en ADS FPS et marqueurs de touche confirmés pour les deux armes en solo et en duel.
- Affichage explicite du stock épuisé.

## P0.6.4 — Arsenal et sensations de tir

- P90 automatique disponible en solo et en duel, avec ses clips de tir et de rechargement. **1** sélectionne le pistolet et **2** le P90.
- Munitions indépendantes par arme et synchronisation des tirs automatiques et de la sélection côté serveur.
- Recul de visée partagé entre solo et serveur, séparé de la dispersion et de la présentation. Sensibilité ADS et réglages persistants par arme dans F1.

## P0.6.3 — Réactivité réseau

- Prédiction locale avec le contrôleur FPS, réconciliation des états confirmés et rejeu borné du déplacement.
- Interpolation distante sur les ticks des instantanés, lissage des corrections de caméra et suppression des avatars au départ.
- Network Lab avec comparaison au mode historique, RTT ajouté par sens, jitter, pertes et diagnostic F4.
- Sondes de glissade, de rampes, de reconnexion et de duel en réseau dégradé.

## P0.6.2 — Duel multijoueur

- Pistolet, visée, rechargement, munitions et états visuels synchronisés entre les deux joueurs de l’Arena Lab.
- Impacts et cadence validés côté serveur. Les tirs confirmés portent un numéro de commande et un tick serveur.
- Points de vie, mort, réapparition, protection temporaire et compteurs d’éliminations et de morts.
- Affichage de l’intervalle de réception des instantanés et scénario de duel reproductible à trois processus.

## P0.6.1 — Fondations multijoueurs

- Menu de connexion à deux joueurs, avec mode hôte, serveur dédié ENet, pseudo et diagnostic de session.
- Simulation des déplacements côté serveur dans Arena Lab. Attribution des spawns, commandes numérotées et confirmées, instantanés interpolés et suppression des personnages déconnectés.
- Minuteur de rechargement indépendant de la posture et des clips, reprise de la visée et interruption volontaire avec le chargeur encore alimenté.
- Vérifications de rechargement en solo et sonde réseau multiprocessus.

## P0.5 — Arena Lab

- Arène industrielle de 40 × 30 m avec deux spawns protégés, une cour, un entrepôt traversant, deux voies latérales et un toit desservi par deux rampes.
- Lancement solo par F6 depuis la scène Arena Lab. Réutilisation du personnage, des armes, de C pour la glissade et des réglages existants.
- Test d’intégration couvrant les collisions, les deux parcours vers le toit, le franchissement et un impact du pistolet sur la géométrie.

## P0.4.7.2.1 — Réticule dynamique et combat en troisième personne

- Réticule lissé selon la dispersion effective, avec projection à la résolution et au FOV courants. Estompage en visée FPS pour dégager les organes de visée.
- Correction des deux bras en glissade et en position allongée, y compris en rampant. La locomotion reste responsable de la pose du tronc.
- C remplace Ctrl pour s’accroupir, déclencher et annuler une glissade. La mémoire des appuis brefs et le réarmement avec Maj maintenue restent actifs.

## P0.4.7.2 — Gunplay dynamique

- Tir et visée disponibles dans les postures mobiles, en glissade, allongé et pendant un saut. Les actions mobilisant les deux mains gardent leurs restrictions. Le rampement montre les bras et le pistolet en FPS.
- Dispersion réelle et cumulative, récupération progressive, réduction en visée et coefficients interpolés selon la posture et la vitesse. Les dégâts et la mémoire d’appui du tir semi-automatique sont conservés.
- F1 ajoute **Combat en mouvement**, un diagnostic et un réticule optionnel. Les valeurs sont persistantes et réinitialisables.
- 490 vérifications headless sous Godot 4.7.2, dont 19 nouvelles.

## P0.4.7.1 — Viewmodel, visée et réactivité

- La découpe du torse d’origine remplace la sphère FPS. Les repères des deux mains corrigent la prise, avec libération de la main d’appui pendant le rechargement.
- Alignement ADS sur la hausse et le guidon, transition synchronisée avec le FOV et le réticule. Rapprochement de la vue épaule et orientation du pistolet selon le regard.
- Un seul appui de tir en attente pendant 100 ms au maximum. Retour de recul distinct pour l’arme et la caméra. Calibration avancée F1, repères et diagnostic facultatifs.
- 470 vérifications headless sous Godot 4.7.2, dont 19 nouvelles.

## P0.4.7 — Immersion FPS et sensations de tir

- Vue hybride équipée avec avant-bras caméra, bas du corps animé et fermeture de la coupe du torse. Le mannequin complet s’affiche en troisième personne et le rechargement suit la même phase dans les deux vues.
- Impulsion de recul avec retour amorti, balancement à la marche et aux mouvements de caméra, alignement de la visée debout et accroupie. L’arme s’abaisse ou se retire selon la posture.
- Flash et impacts temporaires, confirmation distincte des touches à la tête, signaux sonores synthétiques pour le tir et les étapes du rechargement.
- Six réglages F1 persistants pour la position de l’arme et des avant-bras et le volume des retours visuels et sonores. 451 vérifications headless sous Godot 4.7.2, dont 12 nouvelles.

## P0.4.6 — Gunplay Lab

- Pistolet Quaternius semi-automatique, visée, rechargement, munitions, recul visuel et poses en première et troisième personne. La résolution du tir tient compte des couvertures.
- Stand à 5, 15, 30 et 50 m, mannequins statique, marche et course, hitboxes par os, dégâts par zone et par distance, réaction aux impacts et réapparition.
- Réglages F1 persistants pour l’arme, la visée, les dégâts et les mannequins. F4 ajoute le bilan de tir et la courbe de dégâts. T réinitialise le bilan affiché.
- 439 vérifications headless sous Godot 4.7.2, dont 37 nouvelles vérifications du stand.

## P0.4.5.2 — Freinage et contrôle au sol

- Une commande opposée ralentit la glissade dans son axe et peut l’arrêter avant son échéance. En marche et en sprint, elle renforce aussi la décélération au sol.
- Deux réglages F1 persistants contrôlent le freinage supplémentaire, à 12 m/s² au sol et 15 m/s² en glissade par défaut.
- À 60 Hz sur piste plane, la glissade passe de 6,503 m sans commande à 1,367 m avec commande opposée. Dix suites headless passent, dont 14 nouvelles vérifications.
- La comparaison du rampement source et retargeté confirme le besoin d’un cycle ventral plus bas. Le perfectionnement de la réception du saut et du hissage haut est reporté.

## P0.4.5.1 — Diagnostic et réglages d’animation

- Correction des contacts du mannequin par skinning CPU et réglage résiduel indépendant de l’IK. Cadence de rampement recalibrée à 1,5× pour 1,20 m/s.
- Raccords ajustés pour les transitions allongées, la glissade, les deux styles de saut et le hissage. F3 conserve la comparaison du saut.
- F1 ajoute la catégorie Animations, des réglages bornés et persistants, leur remise à zéro et un diagnostic en surimpression. Le format de sauvegarde reste compatible.
- 388 vérifications headless sous Godot 4.7.2, dont 21 nouvelles. Maillage déformé contrôlé sur les animations importées et les transitions en jeu.

## P0.4.5 — Qualité des animations et annulation de la glissade

- Six clips retargetés pour se coucher, ramper, se relever, franchir et effectuer un hissage haut. Les cycles de rampement se raccordent. Les clips de parkour suivent la progression physique. Le hissage bas conserve `ClimbUp_1m` et les deux hauteurs conservent la correction des poignets.
- F3 compare le saut standard aux clips Ninja pendant la session. Les deux styles utilisent les mêmes paramètres physiques.
- Un nouvel appui sur Ctrl annule la glissade. Le joueur se redresse selon le dégagement et reprend ses commandes pendant `Slide_Exit`. Le relâchement de Ctrl ou Maj laisse la glissade se poursuivre.
- 367 vérifications headless sous Godot 4.7.2, dont 15 nouvelles. Contrôle graphique sous Forward+ dans le Movement Lab.

## P0.4.4 — Retouches du mouvement et des animations

- Glissades successives sous sprint continu. Une fois la glissade finie, relâcher Ctrl, retrouver la posture et la vitesse nécessaires, puis appuyer de nouveau. Un appui bref suffit. Maintenir Ctrl ne relance rien.
- Impulsion retouchée, phase aérienne et chute distinctes, réception adaptée à la vitesse de chute. L’impulsion et la gravité physiques du saut restent identiques.
- Position ventrale, descente et remontée synchronisées avec la posture physique, cycle de rampement procédural clairement identifié.
- Hissage calé sur les phases de la trajectoire, avec correction visuelle des poignets à portée du rebord. Le franchissement des obstacles bas reste identique.
- 352 vérifications headless sous Godot 4.7.2, dont 20 nouvelles.

## P0.4.3 — Personnage animé (expérimental)

- Intégration du mannequin Quaternius provisoire avec un squelette et 14 clips ou poses in-place. La couche visuelle lit les états et la vitesse du contrôleur FPS et mélange les transitions sans piloter le corps physique.
- F2 active la troisième personne. Maj+F2 affiche un maillage du bas du corps dans la caméra FPS existante.
- Sources CC0 et remplacements documentés. Les 297 vérifications historiques et 35 nouvelles vérifications headless passent sous Godot 4.7.2.

## P0.4.2 — Parkour et hissage (expérimental)

- Le franchissement démarre au tick de la commande. Sa durée s’adapte à la vitesse d’approche et aux dimensions de l’obstacle. La trajectoire raccorde les vitesses entre la montée, le passage et la reprise.
- Hissage sur plateforme profonde avec sélection contextuelle depuis Espace. Le planificateur commun vérifie le dessus, les appuis et le passage de la capsule. Le contrôleur interrompt le mouvement en cas de collision lors de l’exécution.
- Parcours de parkour à l’est du Movement Lab, réglages F1 et lissage caméra communs, compatibilité du format de sauvegarde.
- 260 vérifications historiques et 37 nouvelles vérifications headless réussies sous Godot 4.7.2.

## P0.4.1 — Franchissement d’obstacles (expérimental)

- Un appui sur Espace en marche ou en sprint tente le franchissement avant le saut classique. Le contrôleur vérifie les dimensions, le passage de la capsule et les appuis à l’atterrissage. Une collision en cours de franchissement interrompt le mouvement.
- Parcours dédié au nord du Movement Lab avec obstacles successifs, plafonds bas et atterrissages obstrués ou sans appui.
- HUD, cadrage caméra et réglages F1 étendus. Les anciens profils et le format de sauvegarde version 2 restent compatibles.

## P0.3.1 — Réglages de glissade et immersion (expérimental)

- Variante de glissade configurable : 4,8 m/s de vitesse minimale, 2 s de durée maximale, décélération de 3 m/s², contrôle directionnel de 30 %. Les réglages P0.3 restent chargeables pour une comparaison directe. Mesures sur piste plane : décélération 3,00 m/s², durée 1,97 s après le déclenchement, distance 8,70 m contre 6,45 m pour P0.3, sans accélération artificielle.
- Courte mémoire de la commande d'accroupissement (0,15 s) : un Ctrl pressé quelques images avant d'atteindre le seuil déclenche encore la glissade, et la cible de sprint reste active pendant la fenêtre au lieu de ralentir immédiatement. Une valeur de 0 conserve le déclenchement P0.3.
- Effets d'immersion procéduraux, indépendants de la physique et désactivables à intensité nulle : inclinaison latérale pendant les déplacements, plongée de caméra à l'atterrissage, cadrage spécifique à la glissade (abaissement et champ de vision) avec fondu de transition. Les transitions de position allongée restent progressives sans lissage supplémentaire.
- Panneau F1 réorganisé par catégories filtrables : Déplacements, Postures, Glissade, Caméra et immersion. Boutons de comparaison P0.3/P0.3.1, neutralisation de l'immersion et réinitialisation complète.
- Persistance compatible : mêmes clés nommées et même version de format 2 ; les profils existants, y compris les fichiers de version 1, restent lisibles et les nouveaux réglages absents reprennent les valeurs de la scène.
- Tests : nouvelle suite `p031_movement_test.gd` (48 vérifications). Les 164 vérifications existantes restent vertes.

## P0.3 — Déplacements avancés (expérimental)

- Glissade déclenchée depuis le sprint, avec conservation de l’élan, décélération, contrôle directionnel limité et effet réglable de la pente.
- Position allongée avec capsule horizontale, rampement dans toutes les directions et vérification du dégagement avant les transitions et les rotations.
- Parcours de glissade et tunnels de rampement ajoutés au Movement Lab. Paramètres intégrés à F1, avec lecture des préférences existantes et enregistrement en version 2.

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
