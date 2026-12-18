# Règles de développement de FPS Sandbox

Si la méthode d’ingénierie partagée est disponible sur le poste, consulter son fichier `AGENTS.md` depuis son emplacement local.

## Contexte Ostravon

FPS Sandbox est un prototype technique d’Ostravon. Godot 4.7.2, GDScript et Forward+ servent à cette expérimentation. Le choix du moteur d’Ostravon reste ouvert.

Au début d’une mission Ostravon, résoudre la racine du coffre à partir de la variable locale `OSTRAVON_VAULT_PATH`. Sous Windows, lire la variable utilisateur si le processus courant ne l’a pas héritée.

```powershell
$vaultRoot = $env:OSTRAVON_VAULT_PATH
if (-not $vaultRoot) {
    $vaultRoot = [Environment]::GetEnvironmentVariable('OSTRAVON_VAULT_PATH', 'User')
}
```

Si le coffre est accessible, lire dans cet ordre son `AGENTS.md`, `_system/contract.md`, `INDEX.md` et `vision/vision.md`. Consulter ensuite la fiche du sujet et seulement les sources nécessaires à la mission. Ouvrir `production/BOARD.md` si la mission porte sur la coordination ou l’état de la production. Si le coffre est inaccessible, le signaler et demander le contexte indispensable à la mission.

Consulter le coffre sur place. Garder les chemins personnels, les secrets et le contenu du coffre hors du dépôt public. Se référer au contrat du coffre pour les conventions de contribution et la validation humaine des décisions. Vérifier l’état Git, la branche, le commit courant et les conflits avant toute écriture.

## Knowledge Bridge (lecture à la demande)

Avant d'intervenir sur un système (construction, rigging, animation, locomotion,
caméra, gunplay, récolte, environnement, performance, inventaire, réseau), suivre
le processus léger de `docs/knowledge/INDEX.md` (racine du dépôt) :

1. identifier le domaine de la mission ;
2. lire l'index et charger uniquement les fiches domaine/workflow pertinentes
   (skill `ostravon-knowledge` ou commande `/knowledge`) ;
3. vérifier les sources originales citées (`REA-Game:…`) lorsque la décision en
   dépend, puis examiner le code, les contrats et les tests actuels ;
4. proposer ou réaliser l'intervention minimale, tester, documenter.

REA-Game reste la source de vérité des recherches ; le Knowledge Bridge n'est
qu'indexation, synthèse et application à Ostravon. Ne pas charger tout
`REA-Game` par défaut. Une REA n'autorise jamais à elle seule une modification
d'architecture, et une hypothèse ne se présente jamais comme un fait. Ne pas
copier de code ou d'assets propriétaires issus des jeux étudiés. Ne pas recopier
le contenu du coffre privé dans le dépôt public.

## Développement du prototype

- Utiliser GDScript typé. Préserver la configuration du projet et les scènes éditables dans Godot.
- Donner des noms anglais aux fichiers, nœuds et symboles de code. Rédiger la documentation en français.
- Garder les scènes de test dans `labs/` et les fonctionnalités dans leur dossier métier. Ajouter une abstraction ou une dépendance uniquement si un besoin établi le justifie.
- Utiliser une unité Godot par mètre. Modifier les zones du Movement Lab dans leurs groupes respectifs. Conserver des collisions qui correspondent aux obstacles visibles.
- Versionner les scènes, scripts et métadonnées Godot utiles, notamment les fichiers `.uid` et les réglages `.import`. Laisser `.godot/` ignoré par Git.
- Avant de livrer une modification, vérifier le diff et lancer les scènes concernées si l’exécutable Godot est disponible. Signaler les vérifications impossibles.
- Attendre la validation humaine avant un commit. La publication sur un dépôt distant exige une autorisation explicite.
