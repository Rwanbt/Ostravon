# Inventaire V2 — interface et HUD d'accès rapide

État : première passe jouable, branche `feat/inventory-in-game`. Les visuels
d'objets restent provisoires (silhouettes vectorielles générées).

## Intention

S'approcher de la sobriété d'ARC Raiders, avec l'instrumentation discrète de
Star Citizen : peu de texte, des surfaces sombres, une seule couleur d'accent,
et une lecture fondée sur les formes plutôt que sur les libellés.

## Ce qui change par rapport à la V1

- Le panneau d'inventaire affiche une grille d'icônes, une jauge de masse et un
  panneau de détails réduit à trois éléments : silhouette, nom, quantité + masse.
- Les descriptions d'objets, les titres de sections et le bouton « Fermer »
  disparaissent. `Tab` reste la seule ouverture/fermeture.
- Les raccourcis affichent un numéro, une icône et une quantité. Le rôle
  (`ARME I`, `OUTIL`…) n'apparaît plus qu'en infobulle, et seulement si
  l'emplacement est vide.
- Les retours sont transitoires (`ASSIGNÉ` / `REFUSÉ`) et s'effacent seuls.
- Un HUD d'accès rapide à six emplacements apparaît en jeu, en bas à droite,
  au-dessus du bloc d'arme existant : compact, semi-transparent, numéro + icône
  + quantité, emplacement actif souligné par l'accent. Il disparaît quand
  l'inventaire ou le menu pause est ouvert.

## Architecture

| Fichier | Rôle |
| --- | --- |
| `ui/inventory/inventory_theme.gd` | Propriétaire unique des couleurs, tailles, rayons et surfaces. |
| `ui/inventory/inventory_overlay.gd` | Panneau `Tab`, grille, détails, bandeau de raccourcis, pilotage du HUD. |
| `ui/inventory/inventory_item_slot.gd` | Case icône + numéro + quantité, glisser-déposer conservé. |
| `ui/inventory/inventory_hud.gd` | Bandeau en jeu, purement présentationnel : il lit la quickbar, ne la modifie jamais. |

Le modèle ne change pas : `InventoryContainer`, `InventoryQuickbar` et
`ItemCatalog` sont inchangés. Les règles de spécialisation de DEC-009 restent
appliquées par `InventoryQuickbar._accepts` (armes en 1–2, outil en 3, soin en
4, bouclier en 5, libre en 6). Une assignation hors catégorie est refusée.

L'emplacement actif du HUD est un état d'affichage : c'est le dernier
emplacement de raccourci sélectionné ou recevant une assignation acceptée. Il
ne déclenche encore aucun équipement réel.

## Dépôt d'objet au sol — comportement attendu (non implémenté)

Le dépôt n'est pas codé dans cette passe : il demande une entité monde, un
ramassage et une autorité de transaction, hors du périmètre de l'UI.

Comportement cible, à respecter lors de l'implémentation :

1. **Identité conservée** : la pile déposée garde son `instance_id`, son
   `item_id` et sa quantité ; elle n'est pas recréée depuis le catalogue.
2. **Transaction atomique** : retirer du sac et créer l'entité au sol réussit
   ou échoue ensemble. Aucun objet ne doit disparaître si le monde refuse le
   dépôt (sol absent, collision, zone interdite).
3. **Pas de perte silencieuse** : un refus laisse la pile dans le sac et
   affiche `REFUSÉ`.
4. **Cible groupée** : un dépôt répété au même endroit alimente un sac de
   butin unique plutôt que de multiplier les entités.
5. **Emplacements de raccourci** : déposer un objet lié à un raccourci libère
   d'abord la référence, puis déplace la pile ; jamais de référence orpheline.
6. **Ramassage symétrique** : reprendre une pile suit les mêmes règles de
   masse et d'empilement que le reste du sac.

Point d'extension prévu dans l'overlay : `_can_drop` / `_drop`. Un dépôt
« hors interface » (vers le monde) devra passer par une méthode dédiée, pas par
ces callbacks qui ne concernent que le sac et les raccourcis.

## Limites connues

- Visuels d'objets provisoires, générés à l'exécution ; aucune illustration
  finale.
- Les emplacements 1–2 affichent les armes du `GunplayWeapon` et leur munition
  chargée ; ils ne sont pas éditables depuis l'inventaire.
- Sélectionner un raccourci ne change pas l'arme équipée ni l'objet en main.
- Aucun test d'inventaire automatisé n'existe dans cette branche ; la V2 a été
  vérifiée par une sonde temporaire (15 contrôles) et par le chargement de
  `movement_lab.tscn`, pas par une suite versionnée.
- Pas de navigation clavier/manette dans la grille, pas de localisation des
  rares libellés.
- Le HUD est ancré en bas à droite et suppose une résolution bureau ; aucun
  placement adaptatif pour écrans très étroits.

## Tester dans Godot

1. Ouvrir `prototypes/fps-sandbox` avec Godot 4.7.2.
2. Lancer la scène `labs/movement_lab/movement_lab.tscn` (F6) ou le jeu (F5 →
   « Movement Lab et Gunplay Lab »).
3. Hors inventaire : le bandeau à six cases doit être visible en bas à droite,
   discret, avec le numéro de chaque case et la munition chargée sur les armes.
4. `Tab` : ouverture, souris libérée, déplacement suspendu, HUD masqué.
5. Cliquer une pile du sac : la silhouette, le nom et « quantité · masse »
   s'affichent à droite. Glisser une pile vers OUTIL/SOIN/BOUCLIER/LIBRE, puis
   l'inverse ; vérifier qu'une catégorie incorrecte répond `REFUSÉ` et que la
   case active du bandeau suit la dernière assignation acceptée.
6. `Tab` : fermeture, souris recapturée, HUD de nouveau visible avec le nouvel
   emplacement actif.
7. Vérifier qu'`Échap` pendant l'inventaire ferme l'inventaire sans laisser le
   jeu figé, puis ouvre le menu pause au second appui.
