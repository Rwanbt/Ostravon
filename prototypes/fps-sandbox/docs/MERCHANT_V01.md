# Marchand V0.1 — prototype local

Première boucle économique du World Lab : récolter → transporter → vendre →
acheter → repartir explorer. Le marchand est un PNJ fixe dans le refuge existant,
alimenté par l'inventaire solo et par un catalogue de prix externe. Aucun
inventaire réseau parallèle, aucune persistance, aucune économie définitive.

## Ouvrir et tester

1. Ouvrir `res://labs/world_lab_v02/world_lab_v02.tscn` dans Godot 4.7.2
   (Forward+), puis **F6**. Le menu principal (F5) ne liste pas le World Lab ;
   la scène se lance directement.
2. Depuis le spawn (0, 12), rejoindre le refuge à (50, 48). Le marchand se
   trouve à l'intérieur, dans l'angle arrière droit, sous l'enseigne **MARCHAND**.
3. Viser le marchand : le prompt `E  Commercer avec le marchand` apparaît.
4. **E** ouvre le comptoir. **Échap** le ferme et rend la souris et
   les déplacements au joueur.
5. Le solde de départ est de **250 crédits** ; la caisse du marchand est de
   **5 000 crédits**. Les deux soldes sont affichés dans le comptoir.

Les raccourcis de récolte existants ne changent pas : **6** pioche, **9** hache,
clic gauche pour frapper, **E** pour ramasser une grume ou un fragment,
**Tab** pour l'inventaire.

## Catalogue initial

`systems/merchant/merchant_catalog.json` est la seule source des prix, du stock
initial et des limites d'échange. Valeurs de la V0.1 :

| Objet | Identifiant | Achat | Vente | Stock | Max / transaction |
|---|---|---:|---:|---:|---:|
| Bois | `lab_wood` | 8 | 4 | 20 | 10 |
| Pierre | `lab_stone` | 6 | 3 | 20 | 10 |
| Fer | `lab_iron_ore` | 20 | 12 | 12 | 5 |
| Hache | `lab_axe` | 100 | 50 | 1 | 1 |
| Pioche | `lab_pickaxe` | 100 | 50 | 1 | 1 |
| Bandage | `lab_bandage` | 25 | 12 | 8 | 5 |
| Pistolet | `lab_pistol` | 200 | 100 | 1 | 1 |
| Munitions | `lab_ammo` | 2 | 1 | 60 | 20 |

Le catalogue ne contient pas de SMG ni de sniper : ces objets n'ont pas de
définition dans `lab_items.json` et ne peuvent donc pas être achetés. Le
pistolet et les munitions sont des objets d'inventaire de test, pas encore liés
aux armes de `GunplayWeapon`.

### Modifier les valeurs

Éditer le JSON, puis relancer la scène. Aucun script métier ne contient de prix.

- `schema_version` : doit rester `1`.
- `currency` : libellé affiché.
- `player_credits`, `merchant_credits` : soldes de départ.
- `stock_slots`, `stock_weight_grams` : capacité et poids de la réserve.
- `items[].item_id` : identifiant existant dans `systems/inventory/lab_items.json`.
- `items[].buy` / `sell` : entiers, `0 ≤ sell ≤ buy`.
- `items[].stock` : unités initiales, réparties automatiquement en piles
  compatibles avec `max_stack`.
- `items[].max_quantity` : plafond d'une transaction sur cet objet.

Un catalogue invalide (identifiant inconnu, doublon, prix incohérent, stock qui
ne tient pas dans la réserve) est refusé en bloc ; l'ancien catalogue reste en
mémoire. Le message est disponible dans `MerchantCatalog.last_error`.

## Architecture

| Fichier | Rôle |
|---|---|
| `systems/merchant/merchant_catalog.gd` | Lecture et validation du JSON. Aucun prix codé en dur. |
| `systems/merchant/merchant_economy.gd` | Devis (`quote`) et transaction (`execute`) atomiques, soldes, stock, limites. |
| `systems/merchant/merchant_shop.gd` | PNJ fixe : modèle réutilisé, animation `Idle`, collision, portée, prompt, ouverture/fermeture, lumière locale. |
| `ui/merchant/merchant_panel.gd` | Comptoir : inventaire, catalogue, soldes, quantité, aperçu, messages. |
| `systems/inventory/inventory_container.gd` | Ajout d'une primitive : `transfer_item_auto` (transfert atomique de N unités d'un objet, fusion et découpage compris). |
| `ui/inventory/inventory_overlay.gd` | Deux points d'extension : `delegate_context_interaction` (E) et `refresh()` après un achat/vente. |
| `labs/world_lab_v02/world_lab_v02.gd` | Instancie le marchand uniquement en solo, dans le refuge. |

Le comptoir et le PNJ ne sont créés que par le chemin solo de `_ready()`.
`configure_network_mode()` et `_ready_network_map()` restent inchangés : la
carte du playtest multijoueur ne contient donc ni marchand ni interface de
commerce.

### Transaction atomique

1. `quote(request)` valide la configuration, l'objet, la quantité (1 à
   `max_quantity`), le stock ou la quantité possédée, les fonds et le plafond de
   solde. Il ne modifie rien.
2. `execute(request)` refait le devis, puis demande à `InventoryContainer` de
   déplacer exactement N unités. Cette primitive planifie sur des copies des
   deux sacs, fusionne les piles compatibles, découpe une pile partielle avec
   un identifiant alloué par l'autorité, et ne valide que si tout tient en
   capacité et en poids.
3. Les objets et l'argent ne bougent qu'après un transfert accepté. Aucun
   rendement (yield) ni rappel entre le transfert et le règlement.
4. Un refus laisse les deux sacs et les deux soldes strictement identiques.
   La somme des crédits reste constante.

## Interface d'intégration avec l'inventaire réseau d'Erwan

Le marchand ne crée aucun inventaire réseau. Il consomme le conteneur du joueur
fourni par l'inventaire existant. Pour l'intégration autoritaire future :

**Contrat attendu côté serveur**

- Un conteneur par joueur exposant au minimum : capacité, poids maximal, lecture
  d'une pile, quantité totale d'un objet, et un transfert atomique de N unités
  vers un conteneur de stock. La primitive locale
  `transfer_item_auto(destination, item_id, quantity, next_instance_id)` est le
  modèle de référence ; l'adaptateur réseau peut l'envelopper sans changer
  `MerchantEconomy`.
- Des identifiants d'instance alloués par l'autorité pour toute pile créée par
  un découpage.
- Le même catalogue d'objets que le serveur (`lab_items.json` ou son successeur).

**Requête de commerce proposée**

```text
{ request_id, merchant_id, item_id, quantity, buying }
```

Le serveur rattache la requête au pair authentifié, à sa position et à son
inventaire de session. Il refait `quote` puis `execute` ; le client n'envoie ni
prix, ni stock, ni solde.

**Réponse proposée**

```text
{ request_id, result: ACCEPTED|reason, item_id, quantity,
  unit_price, total, player_credits, merchant_credits }
```

Le client met à jour l'affichage à partir de cette réponse autoritaire. Les
raisons sont celles de `MerchantEconomy.Result` (fonds, stock, quantité, solde,
transfert refusé).

**Points à valider par Erwan**

- Portée, ligne de vue et disponibilité vérifiées côté serveur ; le prompt et le
  panneau restent de la présentation.
- Idempotence par `request_id` : une requête rejouée ne doit pas débiter deux
  fois. La V0.1 locale est synchrone et n'a pas de rejeu.
- Stock du marchand autoritaire, non fourni par le client ; réapprovisionnement
  éventuel plus tard.
- Un seul inventaire par joueur : remplacer le `Bag` local par l'adaptateur
  réseau, sans faire tourner les deux en parallèle.

## Tests

Depuis `prototypes/fps-sandbox` :

```powershell
$godot = "C:\Dev\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"

& $godot --headless --path . --fixed-fps 60 --script res://tests/merchant_test.gd
& $godot --headless --path . --fixed-fps 60 --script res://tests/merchant_world_lab_test.gd
```

Résultats V0.1 (13/12/2026) :

| Suite | Vérifications | Échecs |
|---|---:|---:|
| `merchant_test` | 252 | 0 |
| `merchant_world_lab_test` | 29 | 0 |
| `inventory_v2_test` | 36 | 0 |
| `inventory_world_loop_test` | 48 | 0 |
| `inventory_equipment_flow_test` | 39 | 0 |
| `mining_lab_test` | 33 | 0 |
| `mining_input_chain_test` | 73 | 0 |
| `physical_timber_test` | 45 | 0 |
| `harvest_transaction_test` | 43 | 0 |

`merchant_test` couvre le catalogue, les huit prix, la répartition du stock, les
achats/ventes, le découpage et la fusion de piles, les refus (fonds, stock,
quantité, poids, places, caisse du marchand, objet non négociable, requête
invalide), l'atomicité de chaque refus et 40 cycles achat/vente sans duplication.
`merchant_world_lab_test` vérifie la position dans le refuge, le corps
collisionnable, le modèle et l'animation `Idle`, le sac réel, les 18 ressources
de récolte, l'ouverture par E via le délégué de l'inventaire, la fermeture par
Échap et le rachat dans la scène.

## Recette manuelle

1. **Interaction** : approcher le marchand, viser, vérifier le prompt, ouvrir avec
   E, fermer avec Échap. Pendant le comptoir, Tab ne doit ouvrir ni fermer
   l'inventaire ; après fermeture, Tab doit de nouveau l'ouvrir. Les déplacements
   et la caméra doivent revenir immédiatement.
2. **Récolte** : miner pierre et fer avec la pioche (6), abattre un pin avec la
   hache (9), débiter, ramasser la grume avec E. Vérifier bois, pierre et fer
   dans l'inventaire (Tab).
3. **Vente** : sélectionner une ressource dans `VOTRE SAC`, choisir la quantité,
   `VENDRE`. Vérifier le solde, le poids et le stock du marchand.
4. **Achat** : sélectionner un outil ou des munitions, `ACHETER`. Vérifier le
   solde, la nouvelle pile et le stock.
5. **Refus** :
   - dépenser jusqu'à moins de 8 crédits puis acheter 10 bois → *Crédits
     insuffisants* ;
   - vider le stock de bois puis acheter 1 bois → *Stock du marchand insuffisant* ;
   - remplir les 20 emplacements du sac puis acheter → *Inventaire : plus de
     place* ;
   - tenter de vendre un composant → *Cet objet n'est pas négociable ici*.
6. **Répétition** : enchaîner au moins 20 achats/ventes du même objet. La somme
   solde joueur + caisse marchand doit rester à 5 250 crédits et aucun objet ne
   doit apparaître en double.
7. **Non-régression** : Tab, quickbar, pioche, hache, fragments, grumes et
   déplacements inchangés. Le mode multijoueur (`multiplayer_lab.tscn`, carte
   World Lab) ne doit pas afficher le marchand.

## Limites connues

- Commerce **solo uniquement** ; aucune RPC de marchand, aucun serveur
  autoritaire dans cette passe.
- **Aucune persistance** : les soldes et le stock repartent du JSON à chaque
  chargement de scène.
- `lab_pistol` et `lab_ammo` sont des objets d'inventaire de test. Les munitions
  achetées ne remplissent pas les chargeurs de `GunplayWeapon`.
- Le SMG et le sniper n'ont pas de définition d'objet ; aucune offre n'est
  proposée. Les ajouter demande d'abord les définitions et leurs assets.
- Interface souris/clavier ; le parcours manette du comptoir est reporté.
- Le stock ne se réapprovisionne que par les ventes du joueur ; aucun
  réapprovisionnement automatique.
- Pas de réputation, taxes, prix dynamiques, enchères ni pénurie simulée.
- Le prompt et le panneau supposent une fenêtre 16:9 ; le panneau défile sur les
  petites résolutions.
- Le marchand reste dans le refuge ; son déplacement n'est pas prévu.
- Le worktree de recette contient l'addon **Terrain3D** non suivi, comme la
  branche World Lab d'origine ; sans lui, la scène ne se charge pas.
- Aucun nouveau modèle 3D, aucune IA, aucun nouveau plugin.

## Périmètre et retour arrière

La branche `feat/merchant-v01` part de `integration/worldlab-coop` et ne touche
ni `dev`, ni la carte réseau servie. Pour revenir à l'état du playtest :
`git switch integration/worldlab-coop` dans un autre worktree ou supprimer le
worktree `Ostravon-merchant-v01`. Le tag local
`playtest-worldlab-coop-2026-12-12` et la copie
`Sauvegardes-Ostravon/worldlab-coop-before-2026-12-12` conservent la version
validée.
