# Contexte de production compact - accès pour une mission

> **Rôle.** Permettre à un agent de rattacher une mission à son **chantier parent** et à son
> **jalon**, puis de connaître son **état**, ses **dépendances**, les **travaux précédents**,
> les **missions concurrentes**, les **décisions applicables** et la **prochaine action**,
> sans charger l'intégralité du registre de production.
>
> Le registre de production vit dans le **Vault privé Ostravon** (hors de ce dépôt) et n'est
> jamais recopié ici. Ce document ne donne aucune autorisation de modifier le gameplay,
> les assets, les animations ou l'architecture.

## 1. Où se trouve le registre (côté Vault privé)

- Variable d'environnement : `OSTRAVON_VAULT_PATH` (voir `MAINTENANCE.md` §1).
- Trois niveaux de fiches, un seul fichier par objet :
  - `production/jalons/` — jalons majeurs ;
  - `production/chantiers/` — chantiers (ensemble cohérent de travaux) ;
  - `production/missions/` — missions concrètes, y compris backlog et archives.
- Vues Obsidian Bases alimentées par les mêmes fiches : `production/pilotage.base`.
- Point d'entrée humain : `production/PILOTAGE.md` dans le Vault (page privée, non copiée ici).

Si le Vault n'est pas accessible : le dire explicitement, s'appuyer uniquement sur les
preuves publiques (`REA-Game`, code, branches, PR) et marquer l'état comme `NON VÉRIFIÉ`.
Ne pas inventer l'état d'un chantier ni une validation humaine.

## 2. Chargement compact avant une mission (max. 6 lectures ciblées)

1. **Domaine** : lire `INDEX.md` puis la ligne utile de `ROUTING_MATRIX.md` (fiche domaine
   + workflow). Ne pas charger les matrices globales sauf besoin explicite.
2. **Chantier parent** : ouvrir **une seule** fiche `production/chantiers/<chantier>.md`
   (ou une seule fiche mission si la mission existe déjà). En extraire : `statut`,
   `priorite`, `dependances`, `blocages`, `prochaine_action`, `validation_humaine`,
   `integration`, `securisation_git`, `disponibilite_version_commune`.
3. **Jalon associé** : lire son code/titre sur la fiche chantier ; n'ouvrir la fiche jalon
   que si la portée ou le critère d'arrêt en dépend.
4. **Travaux précédents** : parcourir les missions liées du même chantier (liens de la fiche
   ou vue « Missions actives » / « Archives ») ; ouvrir un rapport long seulement si une
   décision en dépend.
5. **Missions concurrentes** : vérifier la vue « Missions actives » et les laboratoires ou
   worktrees actifs ; ne pas interrompre un essai en cours.
6. **Décisions applicables** : lire les décisions liées depuis la fiche. Une décision
   acceptée (avec approbateur humain et date) s'applique ; une proposition ne s'applique pas.

## 3. Fiche de sortie attendue (courte, avant d'agir)

L'agent répond en quelques lignes avec :

| Élément | Source |
| --- | --- |
| Domaine(s) et documents KB chargés | `INDEX.md`, `ROUTING_MATRIX.md`, fiche(s) domaine |
| Chantier parent et jalon | fiche chantier / mission (Vault privé) |
| État actuel | `statut`, champs de validation distincts (`validation_technique`, `validation_humaine`, `securisation_git`, `integration`, `disponibilite_version_commune`, `validation_multijoueur`) |
| Dépendances et blocages | fiche chantier / mission |
| Travaux précédents réutilisables | missions liées, branches/worktrees, preuves |
| Missions concurrentes | vue « Missions actives », processus/labs actifs |
| Décisions applicables | liens vers les décisions du Vault (une proposition n'est pas une décision) |
| Prochaine action proposée | `prochaine_action` de la fiche, ajustée si besoin |

## 4. Règles de prudence

- Ne jamais assimiler une réussite technique à une validation humaine ni à un chantier terminé.
- Ne jamais déclarer une validation humaine sans retour explicite de Scott ou d'Erwan.
- Ne pas recopier de contenu privé du Vault dans ce dépôt, ses issues, PR, logs ou artefacts.
- Ne pas charger tout le registre ni tout `REA-Game` : une mission = un chantier + les
  quelques fiches strictement nécessaires.
- Les références de branches, commits et PR restent des preuves techniques à vérifier ;
  elles ne remplacent pas l'état de la fiche.

## 5. Entretien

- Quand une fiche change d'état de façon structurante (décision, intégration, abandon),
  mettre à jour le classement public dans la fiche domaine concernée sans recopier le détail privé.
- Le registre et ses vues sont maintenus dans le Vault privé ; ce document ne contient
  aucune donnée de projet et n'a pas besoin d'être modifié à chaque mission.
