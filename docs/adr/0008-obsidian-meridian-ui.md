# ADR-0008 — Design system natif Obsidian Meridian

Statut : direction V4.1 approuvée ; implémentation du prototype soumise
à revue locale avant publication. 2026-12-10.

## Décision

Conserver Godot Control, Theme, StyleBoxFlat, TextureRect, les scènes
et GDScript. Centraliser l'identité visuelle dans
[ui/design_system](../../prototypes/fps-sandbox/ui/design_system/README.md).
Partager les ressources et variations plutôt que recréer les styles
dans chaque menu. Le HTML V4.1 est une référence de design, non un moteur UI.

Ne pas introduire de WebView, moteur de rendu secondaire, couche de
préférences dupliquée ou nouvelle API réseau. Les racines de menus reçoivent
le thème après import des ressources, ce qui évite l'échec de chargement
précoce des polices et textures sur une installation vierge.

## Conséquences

Accueil, paramètres, réticule, pause, multijoueur, calibration F1, mixage,
diagnostics F4, HUD joueur et laboratoire acoustique héritent d'une
charte commune. Les éléments d'identité provisoires sont distingués
des mesures et commandes effectives. Les fonctionnalités non encore
implémentées dans le jeu ne sont pas ajoutées pour imiter la maquette.

La règle de sélection sans liseré unilatéral est un invariant graphique,
comme la séparation des arrondis interactifs et analytiques et l'usage
strictement décoratif du cuivre. Les tests de design et les captures
natives complètent les suites de non-régression existantes.

Cette décision ne tranche pas le moteur final du MMORPG ni sa charte
des factions ; elle concerne le prototype FPS Sandbox actuel.

## Qualification locale du 10 décembre 2026

Base dev : `7751a0c`. Godot 4.7.2, Linux, Vulkan Forward+, RTX 3060.

- Import depuis une copie source sans cache Godot : réussi, sans erreur.
- Galerie et invariants du design : 42 assertions, également sur la copie vierge.
- Suite complète : 49 suites locales (2 179 assertions), 13 scénarios réseau
  (265 contrôles), total 2 444 contrôles, aucun échec. Les trois contrôles
  négatifs du runner ont bien été rejetés.
- 14 captures PNG natives réussies, résolution de fenêtre 1152×648,
  1280×720 et 1920×1080 ; contrôle des bornes logiques en plus dans les tests.
- `git diff --check` réussi. Aucune publication distante.

Les premières passes ont permis de corriger les références de ressources
lors d'un import vierge et d'améliorer la disposition F1 et les paramètres.
Une sonde réseau intermédiaire a rencontré des scripts en cours d'édition ;
elle ne constitue pas un résultat de qualification. La suite intégrée finale
a été exécutée après stabilisation des fichiers et a réussi.

Restent hors de cette qualification : benchmark GPU comparatif contrôlé,
validation perceptive audio avec périphérique réel, exports mobiles et
validation artistique définitive de l'illustration et de l'emblème.

## Ajustement après essai utilisateur

Les panneaux principaux F1/F4 ont désormais un rayon de 8 px. F4 utilise
un fond à 55 % d’opacité, sans réduire la lisibilité des textes et courbes.
Le graphique de tir conserve son contour mais pas de second fond opaque.
Les autres cartes analytiques restent à 3 px.

## ATH après retour utilisateur

L'ATH natif commun affiche la boussole de la caméra en haut, la vie et la
protection en bas à gauche, l'endurance centrée en bas, les armes et
munitions en bas à droite. Les jauges non reliées sont signalées comme
aperçus ; elles ne modifient aucune mécanique. Le raccord de la branche
d'endurance se fera via le contrat de présentation documenté. La vie
duel reste issue de l'état réseau existant ; aucune mutation du protocole.

## Personnalisation de l'ATH et minicarte

Après retour utilisateur, les fonds du HUD joueur sont supprimés. Les
neuf groupes de présentation partagent le même contrat de réglage global
et par élément, conservé dans les préférences locales. L'éditeur affiche
le HUD natif dans un SubViewport 2D uniquement pour l'aperçu. En jeu la
minicarte utilise une projection vectorielle des obstacles statiques
publics, sans seconde caméra 3D ni entités distantes. Les détails et
limites sont documentés dans le Design System. Les panneaux F1/F4 ne
sont pas concernés par la suppression des fonds.

## Profil par défaut, partage et intégration dev #57

Les préférences validées en jeu deviennent le profil d'usine. Les sauvegardes
nommées et les codes OSH1: utilisent le stockage atomique des préférences.
La minicarte dispose d'un fond réglable à 50 % par défaut, d'un zoom par
portée et de deux formes à surface cartographique égale (diamètre du disque
égal à 2/sqrt(pi) fois le côté du carré). Le reste du HUD reste sans fond.

La branche locale de refonte est basée sur dev `284141b`. L'unique conflit
de fusion portait sur le HUD : l'interface personnalisable est conservée,
et la jauge lit le budget d'endurance réel de la PR #57, y compris l'état
épuisé et le masquage lorsque le budget est désactivé. Aucun coût ni
protocole réseau n'est modifié par ce raccordement. Les assertions
d'endurance sont adaptées au libellé de pourcentage et ciblent le HUD
jouable, pas l'aperçu du menu.

Qualification après intégration : 52 suites locales, 13 scénarios réseau,
2 680 contrôles réussis, 22 captures natives (dont minicarte ronde et zoom).
Import Godot et diff --check réussis. Aucun commit ni publication distante.
