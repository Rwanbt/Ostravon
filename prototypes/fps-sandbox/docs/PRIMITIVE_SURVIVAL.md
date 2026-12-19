# Survie primitive — intégration V0.3, recette de l'étape 1

Session jouable dans le World Lab V0.2 existant : le joueur apparaît **sans
arme, sans outil, sans munition, sans crédit**, récolte des branches mortes ou
des buissons ligneux, des fibres et des pierres, fabrique une corde, une hache
et une pioche, exploite les arbres et les rochers, puis fabrique un établi. Le
placement et l'utilisation de l'établi (C.2/C.3) et l'arc jouable (lot D) ne sont
pas implémentés à cette étape.

## Ouvrir la session

Deux entrées, même laboratoire, aucune scène nouvelle :

1. **Recette rapide** : ouvrir
   `labs/world_lab_v02/world_lab_v02_first_playable.tscn` et lancer **F6**.
   Cette scène hérite du World Lab et active `starting_profile = "first_playable"`.
2. **Depuis le World Lab** : ouvrir `world_lab_v02.tscn`, sélectionner la racine,
   passer `starting_profile` à `"first_playable"` puis **F6**.
3. **Ligne de commande** : `godot --path . -- --profile=first_playable`
   (les arguments après `--` sont lus par le laboratoire).

Sans profil explicite, la session reste la sandbox validée : sac de test,
marchand, armes, munitions, outils et arbres inchangés. La carte multijoueur
(`configure_network_mode`) n'instancie ni la survie primitive ni le panneau de
fabrication.

## Équipement initial

Un profil de survie remplace le sac de test, mais l'arme à feu vit dans la scène
du joueur, pas dans le sac. Les systèmes qui initialisaient quelque chose sont :

| Système | Initialisation | Traitement en profil `first_playable` |
|---|---|---|
| `player/fps_player.tscn` | Nœud `GunplayWeapon` permanent | Conservé pour l'animation de mêlée |
| `systems/gunplay/weapon_runtime.gd` | `_ready()` appelle `restock()` | `disable_firearms()` : chargeurs à zéro, aucun rechargement |
| `systems/gunplay/weapon_input.gd` | Touches 1/2/3, molette, tir | Entrées désactivées par `disable_firearms()` |
| `ui/inventory/inventory_overlay.gd` | `_seed()` sème 8 objets, trois armes et les raccourcis 6-9 | `_seed_profile()` : sac vide, aucune arme, aucun raccourci lié |
| `ui/inventory/inventory_overlay.gd` | Bloc arme du HUD (slots I/II) | Vide quand `firearms_enabled` est faux |
| `systems/merchant/merchant_catalog.gd` | 250 crédits joueur | `player_credits = 0` depuis le profil |
| `labs/harvesting_lab/mining_lab.gd` | `weapon.set_equipped(false)` | Inchangé, puis armes désactivées avant le HUD |
| `systems/primitive/primitive_survival.gd` | Branches, pierres, fibres, buissons | Quantités du profil |

Le profil démarre donc réellement : mains nues, aucun outil, aucune arme à feu,
aucune munition, inventaire vide, zéro crédit. La sandbox conserve son arme, ses
chargeurs et ses 250 crédits. L'absence d'arme au départ ne supprime aucune
acquisition future : l'arc reste fabricable, et une autre session peut reprendre
le profil sandbox avec ses armes.

## Profil `first_playable`

Défini dans `systems/primitive/first_playable.json` :

| Réglage | Valeur | Clé JSON |
|---|---|---|
| Inventaire de départ | vide | `items` |
| Capacité de transport | 20 000 g (provisoire, recette V0.4.1) | `inventory.max_weight_grams` |
| Crédits | 0 | `credits` |
| Branches mortes au sol | 4 objets physiques | `loose_branches` |
| Buissons ligneux | 5 | `woody_bushes` |
| Coups par transition de buisson | 2 | `bush_hits` |
| Branches par transition | 2 puis 1 | `bush_yields` |
| Régénération du buisson | désactivée (0 s) | `bush_respawn_seconds` |
| Pierres libres | 14 objets physiques au sol | `loose_stones` |
| Plantes à fibres | 6, 4 fibres par cueillette, retour après 20 s | `fiber_patches`, `fiber_yield`, `fiber_respawn_seconds` |

Toutes ces quantités sont **configurables sans code** en éditant ce fichier ;
`systems/primitive/survival_profile.gd` valide chaque clé et refuse un profil
invalide sans exposer d'état partiel.

La capacité est temporairement portée à 20 000 g pour la recette First Playable
V0.4.1 : le lot complet de l'établi (6 bois + 4 pierres + 2 cordes = 7 300 g)
et les outils portés (hache, pioche, marteau) laissent ainsi de la marge pour
les ressources ramassées en plus, sans modifier les autres profils.

## Boucle et commandes

- **Clic gauche à mains nues** sur un buisson ligneux : le poing part, puis les
  branches se détachent **au contact de l'animation** (`strike_contact`). Elles
  tombent physiquement et se ramassent avec **E**.
- **Buisson intact → partiel** : deux coups détachent les groupes `Harvest_B` et
  `Harvest_C`, soit deux branches. **Partiel → épuisé** : deux coups détachent
  `Harvest_A`, soit une branche. Un buisson épuisé ne produit plus rien.
- **Clic gauche à mains nues sur un arbre adulte** : refusé, le HUD indique
  qu'une hache est nécessaire. Les arbres ne fournissent plus de branches.
- **E** sur une plante à fibres : cueille les faisceaux existants. La touffe est
  conservée raccourcie après la cueillette, puis restaurée après 20 s.
- **E** sur une branche morte ou une branche tombée : ramassage par le champ
  d'objets existant.
- **E** sur une pierre libre : ramassage ; les rochers exploitables exigent la
  pioche et passent par le minage existant.
- **K** : panneau de fabrication.
- **Tab** : inventaire. Glisser la hache sur n'importe laquelle des **neuf
  cases** (touches 1 à 9), puis appuyer sur la touche de la case pour l'équiper ;
  réappuyer range l'outil et remet les mains libres.
- **Clic molette maintenu / LB** : menu radial des neuf cases ; souris ou stick
  droit pour cibler, molette ou croix ←/→ pour faire défiler les objets de la
  case, relâchement pour équiper, Échap / B pour annuler, centre pour les mains
  libres.
- **Clic gauche avec la hache** : abattage, débit et ramassage inchangés par
  rapport au contrat `PhysicalTimber` existant.

Recettes data-driven (`systems/crafting/recipes_primitive.json`) :

| Recette | Ingrédients | Poste |
|---|---|---|
| Corde | 3 fibres | mains nues |
| Hache primitive | 2 branches + 1 pierre + 1 corde | mains nues |
| Pioche primitive | 2 branches + 2 pierres + 1 corde | mains nues |
| Établi rudimentaire | 6 bois + 4 pierres + 2 cordes | mains nues |
| Arc, flèches, burin, marteau, coffre | — | établi (lot C.3) |

Ressources garanties : 4 branches mortes + 3 branches par buisson × 5 = 19
branches accessibles sans arbre, 14 pierres libres et 6 plantes de 4 fibres,
régénérées toutes les 20 s. Les recettes à mains nues et l'établi sont
atteignables sans commande debug et sans dépendre de la mine.

### Raccourcis et conflits avec l'éditeur

Le panneau de fabrication utilise l'action InputMap `toggle_crafting`, liée à
**K** par défaut et exposée dans les réglages (Interface → Fabrication). **F8 a
été retiré** : dans l'éditeur Godot, F8 arrête la scène en cours et ferme la
fenêtre de jeu pendant une recette humaine.

Audit des autres raccourcis du laboratoire :

- **Tab** reste l'inventaire ;
- **F1** (réglages) et **F11** (plein écran) sont des actions de jeu, pas des
  arrêts de scène ;
- **F9** (diagnostic du laboratoire de minage) et **F10** (métriques du World
  Lab) sont des diagnostics locaux, sans effet d'arrêt ;
- **K** n'est utilisé par aucune autre action du World Lab ; l'Animation Lab le
  lit en direct pour son propre réglage, laboratoire séparé.

Le HUD et l'aide citent la touche par défaut K ; après un remap, le panneau suit
l'action `toggle_crafting`.

### Quickbar universelle et radial

La barre d'accès rapide possède **neuf cases**, sélectionnables par les touches
**1 à 9** (remappables dans les paramètres). Aucune case n'impose de catégorie :
toute instance du sac peut être glissée sur n'importe quelle case, et les armes
existantes du Sandbox peuvent être déplacées entre les cases.

- Chaque case contient une **liste ordonnée** d'objets et un objet mémorisé. Les
  touches 1 à 9 utilisent l'objet mémorisé ; le radial permet de faire défiler
  les autres objets de la case.
- Un outil sélectionné s'équipe ; un second appui le range.
- Une arme d'inventaire (arc) est assignable et sélectionnable, mais reste sans
  action de main tant que le lot D n'est pas livré.
- Un soin, une ressource, une munition ou un objet constructible est assignable
  et sélectionnable sans consommation ni action fictive.
- **Ctrl + glisser-déposer** ajoute à une case occupée sans remplacer les objets
  existants. Le flux manette Y → A ajoute aussi sur une case occupée.
- Un **clic droit** retire l'objet sélectionné ; **Maj + clic droit** vide la
  case. Le **bouton RÉORDONNER** fait tourner l'objet sélectionné dans sa case.
- La case affiche l'icône mémorisée, la quantité, le nombre d'objets (`3`) et la
  position (`2/3`) ; l'infobulle liste tous les objets associés.

**Menu radial** : maintenir le **clic molette** (ou **LB**) ouvre neuf segments
autour d'un centre « MAINS LIBRES » ; la souris ou le stick droit cible, la
molette ou la croix ←/→ fait défiler les objets de la case, le relâchement
valide, Échap ou B annule. La sélection dans le radial est un aperçu : la case
et l'équipement ne changent qu'au relâchement. Un appui bref sans déplacement ne
change rien. Pendant l'ouverture, les déplacements restent actifs, la caméra est
figée, les tirs/frappes sont neutralisés et le monde continue de tourner.

La surbrillance suit l'objet **réellement équipé** ; une assignation seule
n'allume plus la case. C'était la cause du blocage initial : après un
glisser-déposer, la case était marquée active et le premier appui rangeait les
mains au lieu d'équiper la hache. Déplacer le raccourci d'un outil équipé le
laisse équipé, et la surbrillance suit la nouvelle case.

## Interface de fabrication (K)

`ui/crafting/crafting_panel.gd` est une présentation seule ; la validation et la
mutation restent dans `CraftTransaction`.

- catalogue visuel : une carte par recette, icône du résultat, nom, état
  (`Disponible`, `Ingrédients manquants`, `Établi requis`) ;
- panneau de détails : grande icône, nom, poste requis, durée, résumé des
  ingrédients ;
- une ligne par ingrédient : icône, nom, **possédé / nécessaire**, et
  `manque N` en couleur d'alerte ;
- quantité à fabriquer (1 à 9) : les compteurs se recalculent pour la quantité ;
- bouton **FABRIQUER** désactivé si un ingrédient manque, si le poste est
  verrouillé ou si une fabrication est en cours ;
- fabrication par lot : chaque unité passe sa propre transaction atomique ; le
  lot s'arrête proprement à la première unité refusée et annonce le nombre
  réellement fabriqué ;
- fermeture fiable : K, Échap, ouverture du menu pause ; à la fermeture, les
  contrôles sont rendus une seule fois, et pas si le menu pause les possède déjà ;
- réutilisation de l'inventaire : palette (`inventory_theme.gd`) et fournisseur
  d'icônes (`inventory_icon.gd`). `content_root()` expose l'arbre de contrôles
  pour un hébergement futur dans l'inventaire ; K reste un hôte temporaire.

Les icônes des objets primitifs sont désormais les PNG livrés par l'Asset
Factory, résolus par identifiant de catalogue ; une icône absente retombe sur la
silhouette vectorielle.

## Animations et retours

Aucune architecture concurrente n'est créée. La frappe à mains nues réutilise le
système de mêlée :

- `GunplayWeapon.present_bare_strike()` émet la même charge de présentation
  qu'un coup de mêlée (`melee: true`), sans dégâts, sans munition et sans arme
  visible ;
- `GunplayWeaponVisual` joue le coup existant : bras en première personne,
  accent de torse (`StrikeBodyPose`) et IK du poing sur le squelette du monde
  (`GunplaySupportHandPose`), donc l'animation distante existe déjà pour les
  observateurs ;
- `GunplayWeapon.strike_contact` est émis par la présentation au battement de
  contact (`STRIKE_CONTACT_BEAT`), et `PrimitiveSurvival` fait avancer le
  buisson à ce signal. Un délai de sécurité de 0,45 s applique la frappe si la
  présentation est absente (headless, observateur), pour ne jamais perdre une
  récolte ;
- le buisson joue un froissement de feuillage (`leaves01.ogg`) à chaque coup et
  un bois sec (`wood_hit_01.ogg`) à la transition, et balance brièvement son
  feuillage. Ce sont des ressources audio existantes, sans nouveau système.

## Indépendance des arbres

Le scénario demandé est reproduit par `tests/timber_independence_test.gd` :

1. un premier arbre est abattu et débité ;
2. sa bûche est laissée au sol ;
3. un deuxième arbre est abattu et débité ;
4. les deux grumes coexistent, chacune avec son identifiant de stock ;
5. récupérer l'une ne touche ni l'état ni la grume de l'autre.

Aucune variable globale ne porte l'état d'un arbre : les identifiants de stock
(3101+), la grille d'entaille, la transaction de récupération et les corps
physiques sont par arbre. Le test vérifie aussi qu'un coup à mains nues sur un
arbre ne crée aucune branche et ne crédite rien.

## Architecture

| Module | Rôle |
|---|---|
| `systems/primitive/survival_profile.gd` | validation du profil JSON |
| `systems/primitive/primitive_survival.gd` | frappe à mains nues, buissons, objets au sol, cuisine de session |
| `systems/primitive/woody_bush.gd` | trois états livrés, groupes `Harvest_A/B/C`, transitions, régénération |
| `systems/primitive/forage_node.gd` | plante à fibres visible et ramassable |
| `systems/crafting/recipe_catalog.gd` | validation des recettes, sans interface |
| `systems/crafting/craft_transaction.gd` | transaction atomique sur le sac existant |
| `ui/crafting/crafting_panel.gd` | présentation seule (K), catalogue et détails |
| `systems/inventory/item_models.gd` | propriétaire unique des chemins GLB, échelles et repères de prise |
| `systems/inventory/inventory_quickbar.gd` | neuf cases universelles, références d'instances et d'armes, sans catégorie |
| `systems/inventory/inventory_tool_equipment.gd` | outil équipé par identité d'instance, suit ses déplacements de case |
| `labs/world_lab_v02/world_lab_v02_first_playable.tscn` | entrée héritée, même laboratoire |

### Interfaces prévues pour l'autorité serveur

Ces fonctions sont déjà séparées de l'interface et prennent l'état en paramètre ;
elles peuvent être appelées côté serveur sans réécriture :

- `CraftTransaction.can_craft(bag, catalog, recipe, station)` /
  `craft(bag, catalog, recipe, station, new_instance_id)`.
- `PrimitiveSurvival.craft(recipe_id)` (allocation d'instance locale à remplacer
  par l'allocation autoritaire).
- `WoodyBush.strike()` retourne un résultat pur (transition, positions de
  production) que l'autorité peut appliquer ; la présentation ne décide rien.
- `PhysicalTimber.accepts_tool(item_id)` pour la récolte.
- Le ramassage et le dépôt réutilisent `WorldItemField.request_drop` /
  `pickup_aimed`, déjà appelés par le laboratoire de minage.

Aucune de ces fonctions n'est déclarée validée en multijoueur : le lot est solo.
L'issue #91 (récolte multijoueur d'Erwan) n'est pas modifiée ; ce lot ne crée pas
de système de récolte concurrent, il reste sur les transactions d'inventaire et
les identifiants d'objets existants.

## Limites connues

- L'établi se fabrique, se place et ouvre ses recettes par E ; la boucle complète reste à valider en recette humaine.
- L'arc, la flèche et la pile de flèches sont importés avec leurs icônes et leurs
  formes de tension `Tension`, mais aucun tir n'est implémenté (lot D).
- Les modèles de bras première personne restent ceux du prototype.
- Le panneau K ne se pilote pas entièrement à la manette (navigation clavier,
  souris et molette).
- Le nombre de places du sac reste la grille standard (20).
- Tous les pins décoratifs ne sont pas récoltables : étude et options dans
  [HARVESTABLE_TREES.md](HARVESTABLE_TREES.md), sans refonte dans ce lot.
- L'orientation du tranchant de la hache livrée est `+X` alors que le contrat
  initial visait `-X` ; le contact utilise le repère réel du modèle, mais le rendu
  du swing reste à valider à l'œil en recette humaine.

## Recette humaine V0.1 — 13 décembre 2026

Quickbar universelle, multi-objets et radial validés fonctionnellement au
clavier et à la souris : **11 OK, 0 KO, 1 à améliorer (lisibilité), 3 non testés
(déplacement/retrait d'un raccourci, manette), ergonomie 8/10**. Les améliorations
esthétiques sont reportées au lot dédié, sans modification dans cette mission de
sécurisation.

## Vérifications

```bash
godot --headless --path . --script res://tests/primitive_asset_integration_test.gd
godot --headless --path . --script res://tests/survival_profile_test.gd
godot --headless --path . --script res://tests/craft_transaction_test.gd
godot --headless --path . --script res://tests/crafting_panel_test.gd
godot --headless --path . --script res://tests/primitive_survival_lab_test.gd
godot --headless --path . --script res://tests/quickbar_universal_test.gd
godot --headless --path . --script res://tests/quickbar_multi_test.gd
godot --headless --path . --script res://tests/radial_menu_test.gd
godot --headless --path . --script res://tests/woody_bush_test.gd
godot --headless --path . --script res://tests/timber_independence_test.gd
```

`primitive_asset_integration_test` contrôle l'import de chaque modèle, la hauteur
de la hache à 0,72 m dans la vue en main, la présence des formes `Tension` de
l'arc et les groupes des trois états du buisson.
`primitive_survival_lab_test` monte la scène First Playable puis la scène sandbox
dans la même exécution et vérifie les deux, y compris le refus des touches
d'arme. `quickbar_multi_test` vérifie les listes ordonnées, l'ajout sans
remplacement, le défilement, la mémorisation, le retrait, la réorganisation et
la réconciliation des références. `radial_menu_test` couvre l'ouverture au clic
molette/LB, les neuf segments, la molette et la croix, la validation, les
annulations, l'appui bref, Tab/K/Échap, la zone morte et les fermetures forcées ;
il accepte `-- --captures <dossier>` pour les captures fenêtrées.
`woody_bush_test` et `timber_independence_test` pilotent les entrées
réelles (clic, E) ; `crafting_panel_test` et `timber_independence_test`
acceptent `-- --captures <dossier>` pour produire des captures en fenêtre réelle.
