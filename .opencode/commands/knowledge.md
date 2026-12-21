---
description: Route une mission via le Knowledge Bridge Ostravon
---

Mission : $ARGUMENTS

Avant toute proposition ou modification :

0. Lis `docs/knowledge/PRODUCTION_CONTEXT.md` et, si le Vault privé est accessible (`OSTRAVON_VAULT_PATH`), ouvre uniquement la fiche du chantier parent : état actuel, dépendances, travaux précédents, missions concurrentes, décisions applicables, prochaine action. Sinon indique `NON VÉRIFIÉ`.
1. Lis `docs/knowledge/INDEX.md` et applique sa table de routage. Pour une
   mission liée à une factory, un outil, un matériau, une licence ou une
   animation, consulte la ligne utile de `docs/knowledge/ROUTING_MATRIX.md`.
2. Charge uniquement les fiches `docs/knowledge/domains/…`, le workflow et les
   registres ciblés (`TECHNOLOGY_REGISTRY.md`, `TOOL_SELECTION.md`,
   `PROVENANCE_REGISTRY.md`) pertinents ; ne charge pas tout le corpus REA-Game.
3. Examine l'implémentation Ostravon actuelle (branche/worktree, fichiers,
   contrats, tests) avant de conclure.
4. Sépare les faits `REA-CONFIRMED`, `REA-DECLARED`, `REA-VERIFIED_LOCAL`,
   `REA-INFERRED`, `REA-PUBLIC`, `REA-UNKNOWN` des constats `OST-DOC`/
   `OST-CODE` et des propositions. N'invente aucune connaissance ; vérifie la
   source originale (`REA-Game:…`) si la décision en dépend.
5. Rends une synthèse concise : domaine(s), sources chargées et niveau de
   preuve, chantier parent et état actuel, dépendances, missions concurrentes,
   décisions applicables, systèmes/fichiers concernés, limites, intervention minimale ou
   expérience recommandée avec protocole de validation, risques. Ne modifie pas
   le gameplay, les assets ou les animations hors du périmètre demandé et ne
   pousse rien sans autorisation.
