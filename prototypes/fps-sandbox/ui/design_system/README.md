# Obsidian Meridian V4.1 — interface native

Référence artistique validée le 10 décembre 2026 pour le prototype Ostravon.
Le thème Godot est la source de vérité visuelle ; les menus restent des
contrôles et conteneurs natifs, avec leurs signaux et leur logique existante.
Aucun navigateur embarqué, addon UI ou dépendance réseau à l'exécution.

## Contrat graphique

| Rôle | Couleur |
|---|---|
| Carbone | #111417 |
| Graphite | #252B2E |
| Titane | #929DA2 |
| Ivoire | #D6D2C4 |
| Sauge minérale | #B6AF93 |
| Cuivre décoratif | #B87954 |

- Boutons principaux 14 px, standards 12 px, navigation 10 px, champs 8 px,
  panneaux analytiques 3 px, graphiques sans arrondi. Exception validée :
  panneaux principaux F1/F4 8 px ; fond F4 à 55 % d’opacité, texte et
  courbes opaques. Le graphique F4 ne superpose pas de second fond.
  Les diagnostics mouvement et tir F4 partagent une colonne gauche de
  288 px (espacement 8 px), avec retours à la ligne et graphique adaptable.
  La colonne se réduit proportionnellement si la hauteur est insuffisante,
  en réservant la zone basse du HUD par défaut. Les données restent complètes.
- La sélection est une surface neutre et un contour complet. **Interdit :
  liseré d'accent sur un seul côté**, quelle que soit la direction.
  Le focus clavier possède également un contour complet.
- Le cuivre est réservé aux pistes décoratives. Ni boutons, ni sélection,
  ni valeurs analytiques en cuivre. Les pistes du header continuent jusqu'à
  son bord physique droit ; les éléments décoratifs n'interceptent pas les entrées.
- Texture carbone légère et image architecturale illustrative, non présentée
  comme une capture du monde définitif. Réticules : préférences existantes,
  blanc par défaut, pas de réinterprétation du profil sauvegardé.
- Inter (interface), Space Grotesk (titres), IBM Plex Mono (données).
  Les trois polices et leurs licences SIL OFL sont embarquées dans assets/fonts.
  Provenance : https://github.com/google/fonts/tree/1179807583d55291a13604e30b6affd988d08bb4/ofl
  (inter, spacegrotesk et ibmplexmono). Les SVG et le grain sont des ressources
  originales de cette maquette.

## Utilisation

Appliquer `ostravon_theme.tres` au contrôle racine du menu dans _ready
ou par une référence de scène importée. Les enfants héritent du thème.
Ne pas le déclarer dans project.godot comme thème global précoce : lors
d'un premier import vierge, les polices et SVG ne sont pas encore importés.
Les variations natives incluent PrimaryButton, NavigationButton, GhostButton,
CompactButton, AnalyticPanel, CalibrationPanel, DiagnosticsPanel, DiagnosticsPlot,
MenuPanel, SettingsPanel, HudPanel,
HeadingLabel, MutedLabel, AccentLabel, MetricLabel et DataLabel.
Réutiliser menu_header.tscn pour les menus avec en-tête, plutôt que
redessiner les pistes indépendamment.

La galerie component_gallery.tscn expose les composants en isolation.
Ses exemples de mesures sont explicitement illustratifs. En jeu, conserver
les vraies données HUD/diagnostics et les véritables bus du mixeur.

Les préférences restent détenues par PlayerPreferences et les réglages
du laboratoire par leurs contrôleurs existants. La navigation des paramètres
conserve les sept catégories réellement implémentées ; ne pas ajouter de
fausses options. Le header compact est limité à la colonne de navigation gauche.
Seule la sélection latérale identifie la catégorie active, sans titre
redondant ni en-tête transversal. Les panneaux de réglages et d’aide
commencent à la même hauteur que le header pour maximiser la surface utile. Le panneau contextuel se retire sur les petites largeurs
logiques et sur les pages qui nécessitent davantage de place. Les faders
F1 modifient les huit niveaux existants, sans simuler un signal audio.

## ATH joueur

`ui/hud/player_hud.gd` partage le même affichage entre les laboratoires
jouables, l'arène solo et le joueur local en multijoueur, en FPS, TPS et
première personne avec corps visible. Haut centré : boussole graduée
calculée depuis la caméra active (nord = -Z, est = +X, angles 0–359°).
Bas gauche : vie ivoire et protection titane dessous ; bas centré :
endurance sauge minérale ; bas droite : arme, munitions et rechargement.
Les panneaux F4 et les indications de touches libèrent la place du HUD.

La vie multijoueur lit exclusivement `ArenaDuelState` (santé, maximum,
score, réapparition et protection temporaire). La vie solo est une
référence visuelle de 100 PV identifiée LAB, sans simulation de dégâts.
L'endurance est désormais raccordée à `FpsController.stamina` après
intégration de la PR #57 : pourcentage réel, état épuisé, masquage si le
budget est désactivé. L'armure est encore un aperçu, sans données métier.
Le laboratoire acoustique n'a pas de personnage : il utilise les mêmes
emplacements avec des valeurs indisponibles et une boussole réelle liée
à sa caméra d'observation.

Pour brancher le futur système d'armure, appeler
`set_armor_display(current, maximum)` sur l'ATH local. Les échantillons
non finis ou de maximum nul rendent la jauge indisponible ; les valeurs
sont bornées uniquement pour l'affichage. Ne pas dupliquer le budget
d'endurance, ses coûts, sa régénération ni l'autorité réseau dans le HUD.

### Personnalisation et immersion

Tous les conteneurs de l'ATH joueur sont sans fond (StyleBoxEmpty).
La minicarte seule dessine un fond carbone indépendant (50 % par défaut).
Les contours des textes, pistes de jauge et tracés de carte restent
visibles pour assurer leur lisibilité. Les panneaux techniques F1/F4
conservent leurs styles distincts validés.

L'onglet ATH possède un aperçu natif fixe avec données illustratives,
le réticule actuel comme repère, et neuf blocs configurables indépendamment :
vie/score, protection, endurance, arme/munitions, boussole, minicarte,
notifications, aide des commandes et emplacements d'armes. L'aide et les
emplacements sont masqués par défaut. Les emplacements affichent les
armes réellement disponibles et la sélection actuelle.

Chaque bloc : visibilité, opacité 0–100 %, échelle 50–150 %, position X/Y
normalisée sur la surface disponible, déplaçable dans l'aperçu.
L'ATH possède également une visibilité, une échelle et une opacité
générales ; les échelles et opacités se multiplient. Les éléments sont
bornés à l'écran ; les chevauchements résultant d'une composition
personnalisée restent sous contrôle du joueur. Réinitialisation par
élément ou globale. Les profils sont enregistrés atomiquement dans la
section optionnelle hud du fichier de préférences existant (format 4).
Les valeurs d'usine correspondent au dernier ATH validé en jeu (opacité
générale 99 %, vie/protection/endurance/boussole 70 %, minicarte 60 %,
munitions 50 %, notifications 80 %). La position verticale de la vie
est conservée, avec protection contre le chevauchement aux petites résolutions.
Jusqu'à 32 profils nommés sont persistés dans hud_profiles. Les codes
OSH1: exportent uniquement le profil actif sous forme de JSON encodé en
base64 ; validation stricte de la structure, limites de taille, aucun
changement si le code est invalide. Les imports restent séparés du réticule.
Aucun réglage de gameplay ni profil de réticule n'est modifié.

Minicarte : projection X/Z des volumes CSGBox et colliders BoxShape3D
statiques de la carte locale, contours et fond réglable, centrée sur le joueur
(ou la caméra d'observation), nord fixe ou orientation caméra, rayon
15–100 m (zoom par portée). Forme carrée ou ronde à surface utile égale ;
le diamètre rond vaut 2/sqrt(pi) fois le côté carré, à la même échelle
métrique. Le rayon affiché reflète la portée réelle de la forme.
Les segments sont découpés sur la limite du carré ou du disque.
L’opacité du fond (50 % par défaut) se multiplie avec les opacités HUD
globale et locale, sans atténuer les tracés indépendamment.
Géométrie mise en cache au chargement ; déplacement du marqueur
et recadrage à 10 Hz maximum ; pas de seconde caméra 3D. Le laboratoire
acoustique reconstruit sa carte lors du changement de scénario et de
configuration de porte/paroi. Pas de suivi d'adversaires, de butin,
de brouillard de guerre, de navigation ni de séparation des étages :
ce sont des fonctionnalités futures, dépendantes des systèmes métier
et des règles de visibilité du MMORPG.

La suite `hud_customization_test.gd` vérifie la persistance, la validation,
le déplacement, les réglages, la géométrie de carte et l'absence de fond.
La suite `player_hud_test.gd` couvre les directions cardinales, le passage
FPS/TPS, la géométrie des panneaux, les entrées de jauges, les données de
duel, la déconnexion et le mode observateur.

## Vérification (depuis prototypes/fps-sandbox)

Linux, Godot 4.7.2 :

```sh
godot --headless --editor --import --path .
XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . --script res://tests/design_system_test.gd
tests/run_all.sh "$(command -v godot)"
godot --path . res://ui/design_system/component_gallery.tscn
```

Captures natives reproductibles (session graphique réelle, données isolées,
sortie PNG locale, pas de modification des préférences du joueur) :

```sh
XDG_DATA_HOME="$(mktemp -d)" \
OSTRAVON_UI_CAPTURE_DIR="$(realpath -m ../../build/ui-validation)" \
godot --path . --windowed --resolution 1280x720 --audio-driver Dummy \
  --max-fps 30 --script res://tools/ui_capture.gd
```

Les captures prouvent le rendu natif et la géométrie à plusieurs résolutions,
pas la performance GPU comparative. Les réglages de périphériques physiques,
les exports mobiles et le décor définitif nécessiteront leur qualification
propre. La résolution logique dépend du stretch existant du prototype.
