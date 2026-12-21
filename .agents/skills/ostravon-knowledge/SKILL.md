---
name: Ostravon Knowledge Bridge
description: Sélectionne et charge uniquement les connaissances Ostravon et REA-Game pertinentes pour une mission (construction, rigging, animation, locomotion, caméra, gunplay, récolte, environnement, performance, inventaire, réseau), avant toute intervention sur un système d'Ostravon.
---

# Ostravon Knowledge Bridge

Objectif : retrouver rapidement les recherches pertinentes, les architectures
observées, les techniques réutilisables, les erreurs à éviter, les limites des
connaissances, les systèmes Ostravon concernés et les expérimentations
envisageables — **sans charger tout le corpus REA-Game**.

Base du dépôt : les chemins ci-dessous sont relatifs à la racine du dépôt
Ostravon. `REA-Game:<chemin>` désigne la racine du dépôt REA-Game (source de
vérité technique).

## Procédure

0. Avant les fiches techniques, lire `docs/knowledge/PRODUCTION_CONTEXT.md` et ouvrir uniquement la fiche du chantier parent dans le registre privé (`OSTRAVON_VAULT_PATH`) : état actuel, dépendances, travaux précédents, missions concurrentes, décisions applicables, prochaine action. Vault inaccessible = état `NON VÉRIFIÉ`, ne rien inventer.
1. Lire `docs/knowledge/INDEX.md` (table de routage, conventions de preuve).
2. Identifier le ou les domaines ou factories de la mission. Pour une mission
   liée à une factory, un outil, un matériau, une licence ou une animation,
   ouvrir la ligne utile de `docs/knowledge/ROUTING_MATRIX.md`, puis charger
   **uniquement** les fiches, le workflow et les registres ciblés indiqués
   (`TECHNOLOGY_REGISTRY.md`, `TOOL_SELECTION.md`, `PROVENANCE_REGISTRY.md`).
   Ne charger `CAPABILITY_MATRIX.md`, `APPLICATION_MAP.md`, `BACKLOG.md` ou
   `GAPS.md` que si la mission le nécessite.
3. Pour toute décision qui dépend d'un fait précis, ouvrir la source originale
   citée (`REA-Game:…`, code/contrat/test Ostravon). Si une source est
   inaccessible, le dire et ne rien inventer.
4. Examiner l'implémentation Ostravon actuelle et la branche/worktree concernés
   (`git worktree list`, README de lab, tests). Signaler les travaux locaux non
   suivis ou non fusionnés.
5. Distinguer les étiquettes `REA-CONFIRMED`, `REA-DECLARED`,
   `REA-VERIFIED_LOCAL`, `REA-INFERRED`, `REA-PUBLIC`, `REA-UNKNOWN`,
   `OST-DOC`, `OST-CODE`, `BRIDGE-PROPOSAL`. Aucune REA n'est une observation
   runtime de gameplay ; ne pas confondre fonctionnalité publique et
   architecture analysée.
6. Répondre avec : domaine(s), documents chargés, systèmes/fichiers actuels
   concernés, sources REA et niveau de preuve, limites/incertitudes,
   intervention minimale ou expérience recommandée, protocole de validation.
7. Ne jamais copier du code, des assets ou des valeurs de jeu ; ne jamais
   présenter une hypothèse comme un fait ; une REA n'autorise pas à modifier
   l'architecture d'Ostravon. Ne pas modifier le gameplay, les assets ou les
   animations en dehors du périmètre explicitement demandé.
8. Après une connaissance validée, mettre à jour la fiche domaine concernée si
   un fait Ostravon change (sans recopier de contenu privé du Vault).
