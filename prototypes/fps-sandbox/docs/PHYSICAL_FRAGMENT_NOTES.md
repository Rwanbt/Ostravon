# Objets physiques au sol — enseignements (Mining V0.3)

Retour d'expérience de `fragment_fall.gd` et des objets du monde
(`WorldItemField`, `InventoryWorldDrops`). À lire avant d'ajouter une ressource
ou un objet qui tombe. Aucune refonte : ce sont des règles de câblage.

## 1. Un corps ne prouve son repos que s'il rapporte ses contacts

`RigidBody3D.get_contact_count()` renvoie toujours **0** tant que
`max_contacts_reported` n'est pas réglé (valeur par défaut : 0). Une condition
de stabilisation basée sur les contacts ne peut donc jamais être satisfaite, et
la conversion finit par être déclenchée par un délai fixe : l'objet est figé en
l'air là où il se trouvait. C'était le défaut observé (fragments suspendus).

Règle : `max_contacts_reported = 4` dès la création, et **aucun délai fixe ne
doit immobiliser** un objet en mouvement. Un délai ne sert que de garde-fou pour
un objet qui est sorti du monde.

## 2. La stabilisation, pas le chrono

Critère retenu : `sleeping` **ou** (vitesse linéaire et angulaire faibles **et**
au moins un contact) maintenu quelques dixièmes de seconde. La mise en sommeil
physique (`can_sleep = true`) est le repos naturel : ne pas la désactiver.

## 3. La physique résout la pile, pas une projection au sol

Reposer l'objet par sonde verticale sur le sol écrase toute accumulation et
fait se recouvrir les objets. Conserver **la position de repos calculée par la
physique** : les objets s'empilent, se poussent et restent cohérents avec ce que
le joueur voit. Une projection au sol n'est qu'un repli pour un objet qui est
sorti du monde.

## 4. Même boîte pour la chute et l'objet au sol

La forme du corps qui tombe doit avoir la **même taille** que la boîte de
l'objet au sol (`WorldItemField.DROP_SIZE`, 0,30 m) : ce que la physique empile
est exactement ce que le ramassage retrouve, sans décalage ni intersection.

## 5. Collisions entre objets

Couche et masque à 1 : les objets qui tombent se heurtent entre eux, contre le
monde et contre les objets déjà posés. Un objet qui apparaît **dans** une pile
existante est violemment éjecté : lancer depuis la surface frappée, légèrement
vers l'extérieur, jamais depuis le centre d'un tas. Deux corps créés au **même
point exact** s'interpénètrent avant que le solveur ne les sépare : un léger
étalement de pose et une variation d'impulsion évitent ce faux défaut.

## 6. Un seul système d'objets au sol

La chute n'est pas une phase à convertir : le corps qui tombe **devient**
l'objet ramassable, adopté par `WorldItemField` (`request_drop(..., body)`). Il
continue donc à rouler, à dormir et à se réveiller quand son support disparaît,
sans duplication ni second registre. `InventoryWorldDrops` reste l'autorité des
piles ; la vue suit la position vivante du corps.

## 7. Coût physique

Un corps en chute coûte un corps rigide de plus ; converti, il redevient un
`StaticBody3D` (gratuit) et dort. Vérifier après chaque scénario qu'il ne reste
aucun `FallingFragment` dans l'arbre : c'est l'indicateur de coût retenu.
