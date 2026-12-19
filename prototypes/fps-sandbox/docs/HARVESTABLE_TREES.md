# Arbres récoltables à la demande — étude

État : **étude seule**. Aucune refonte de la forêt n'est implémentée dans cette
mission. Ce document compare des solutions compatibles avec le manifeste du
World Lab et le futur système réseau, sans instancier des centaines de corps
physiques.

## Situation mesurée

Manifeste `labs/world_lab_v02/placement_manifest_v02.json` :

| Type | Nombre | Rendu | Collision | Récolte |
|---|---|---|---|---|
| `pine` | 380 | MultiMesh (3 variantes) | Aucune | Non |
| `timber` | 6 | `PhysicalTimber` complet | Trimesh du tronc | Oui |
| `stone` | 40 | MultiMesh | 36 boîtes (les 4 plus petits restent traversables) | Non |
| `stump` / `log` | 8 / 12 | MultiMesh | Aucune | Non |
| `deposit` | 12 | `ResourceNode` | Selon le manifeste | Minage |

Les 380 pins décoratifs sont dessinés en un seul `MultiMesh` par variante et
par sous-maillage : c'est ce qui rend la forêt peu coûteuse. Instancier un
`PhysicalTimber` par pin coûterait un tronc maillé, une coque de collision
trimesh, une grille d'entaille, un `Label3D` et un `RigidBody3D` potentiel pour
chaque arbre — soit environ 380 corps physiques et autant de scripts.

## Contraintes à respecter

1. Le manifeste reste **l'autorité d'identité et de placement** : chaque arbre a
   un identifiant stable (`timber_001`…) et une transformation autoritaire.
2. Aucune duplication de récolte : l'identifiant de stock (`stock_instance_id`)
   doit rester unique, comme aujourd'hui (`FIRST_STOCK_INSTANCE_ID + index`).
3. Le contrat réseau futur doit pouvoir désigner un arbre par identifiant stable,
   sans dépendre d'un nœud instancié côté client.
4. Le budget doit rester borné : le nombre d'arbres physiques actifs ne doit pas
   dépendre du nombre total d'arbres.
5. Le MultiMesh décoratif ne doit pas se superposer au tronc physique activé.

## Options examinées

### Option A — réservoir de récolte à la demande (recommandée)

Un `TimberStreamer` maintient un **réservoir borné** de N arbres physiques
(P = 8 à 16) autour du joueur :

- distance d'activation D = 25 à 30 m, tri par distance au joueur ;
- à l'entrée dans D : instancier un `PhysicalTimber` sur la transformation du
  manifeste, avec `stock_instance_id` dérivé de l'identifiant de placement ;
- masquer l'instance MultiMesh correspondante (transformée mise à l'échelle 0
  dans son propre lot, ou lot « décoratif » reconstruit sans cet index) ;
- à la sortie de D : ne désactiver que les arbres **intacts** (`STANDING`, aucune
  entaille, aucune branche retirée, aucune grume au sol) ; les arbres travaillés
  restent actifs jusqu'à un état terminal ou la persistance de la zone ;
- l'état par arbre (état, grille d'entaille, stock) est sérialisé par
  identifiant stable, pas par index de nœud.

Coût : N troncs physiques au maximum, indépendamment de 380. Compatible réseau :
le serveur peut garder l'état autoritaire de tous les arbres récoltés, le client
n'activant que la présentation proche.

Risque : le masquage d'une instance MultiMesh est propre à Godot 4 (pas de
visibilité par instance) ; il faut soit déplacer l'instance hors du volume, soit
reconstruire le lot sans elle. Cette mécanique appartient au futur chantier
forêt, pas à cette mission.

### Option B — collider de récolte léger, promotion au premier coup

Chaque pin proche reçoit un simple `StaticBody3D` capsule (pas de tronc maillé,
pas de grille). Au premier coup de hache, il est promu en `PhysicalTimber`
complet et le collider léger disparaît.

Avantages : coût mémoire plus faible qu'un `PhysicalTimber` dormant.
Inconvénients : deux modèles de collision à maintenir, une promotion à gérer en
plein swing, et une fenêtre où le joueur peut frapper un arbre qui n'a pas encore
d'état complet. Le gain par rapport à l'option A est marginal pour six à seize
arbres actifs.

### Option C — interaction sans corps physique

Aucun collider d'arbre : le tir de visée est résolu par calcul contre des
cylindres issus du manifeste.

Avantages : zéro corps physique, coût minimal.
Inconvénients : réécrit la règle de portée et de ligne de vue aujourd'hui portée
par `WorldItemField.tool_hit()` et `PhysicalTimber`, et casse le contrat de
récolte existant (rayon sur collider réel). Refusée : ce serait une refonte
déguisée.

## Recommandation

**Option A**, avec un réservoir de 12 arbres, une distance d'activation de 30 m
et une désactivation limitée aux arbres intacts. Elle conserve le contrat
`PhysicalTimber` tel quel, borne le coût, et laisse le manifeste autoritaire.

Points à trancher avec Erwan avant le chantier :

- Qui possède l'état d'un arbre récolté hors de portée d'activation : serveur
  seul, ou persistance de zone ?
- Comment le client apprend qu'un arbre lointain a été abattu (identifiant
  stable + révision d'état) ?
- Faut-il activer les pins décoratifs proches même sans récolte, pour la
  physique de chute des autres arbres ? Aujourd'hui les pins décoratifs n'ont
  aucune collision, donc un tronc qui tombe les traverse.

## Ce qui n'est pas fait ici

- Aucun `TimberStreamer`, aucun masquage MultiMesh, aucune persistance.
- Le nombre d'arbres récoltables reste 6, tous disponibles dans le profil
  `first_playable`.
- Aucun changement du manifeste ni du générateur de forêt.
- Depuis la V0.3, les arbres adultes ne fournissent plus de branches à mains
  nues : la branche vient du buisson ligneux et des branches mortes au sol. Le
  tronc reste réservé à la hache, sans modifier ce contrat de récolte.
