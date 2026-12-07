# ADR-0002 — Workflow de branches et protection proposée de `dev` et `main`

- Statut : **proposé, en attente de décision humaine** (rien n'est activé)
- Date : 2026-12-07
- WorkItem : #23

## Contexte

Branches : `dev_erwan` et `dev_scott` (travail personnel), `feat/*` (sujets), `dev` (intégration), `main` (production). Depuis ADR-0001, tout push sur `dev` ou `main` déclenche un déploiement. Ces deux branches doivent donc recevoir uniquement du code revu et testé.

État constaté le 2026-12-07 :

- aucune protection active ;
- branche par défaut du dépôt : `feat/p0641-arsenal-hotfix`. Ce n'est pas bloquant pour ADR-0001 (`push` + `workflow_call`), mais c'est trompeur pour les contributeurs et pour les liens « Code ».

## Décision proposée

1. **Flux** : `dev_<nom>` ou `feat/*` → PR vers `dev` → PR `dev` → `main`. Pas de push direct sur `dev` ni sur `main`, y compris pour l'agent IA.
2. **Protection de `dev`** (ruleset GitHub) :
   - PR obligatoire, 1 approbation de l'autre développeur ;
   - vérifications obligatoires : `CI / policy`, `CI / tests`, `CI / server-smoke` (jobs de `ci.yml` sur `pull_request`) ;
   - branche à jour avant fusion, squash merge, historique linéaire ;
   - suppression et force-push interdits.
3. **Protection de `main`** : les mêmes règles, plus :
   - PR uniquement depuis `dev` (règle de revue manuelle, GitHub ne pouvant pas filtrer la branche source) ;
   - tags `v*` protégés : création réservée aux administrateurs, ni suppression ni mise à jour.
4. **Releases immuables** : activer « Immutable releases » dans les réglages du dépôt, pour que les releases `v*` et leurs fichiers ne puissent plus être modifiés après publication.
5. **Branche par défaut** : passer à `dev` (recommandé) ou `main`.
6. **CODEOWNERS** : `.github/` et `infrastructure/` relus par les deux développeurs. Le fichier n'est pas créé dans cette PR, car l'identifiant GitHub de Scott n'est pas connu : un CODEOWNERS invalide bloquerait des revues.

## Alternatives rejetées

- **Laisser `dev` libre et ne protéger que `main`** : un push direct sur `dev` déploie immédiatement sur le serveur de dev, sans revue.
- **Environnements GitHub avec approbation** : redondants avec la protection de branche, et ils exigeraient de donner aux workflows de release des secrets d'environnement dont ils n'ont pas besoin.

## Conséquences

- Les PR doivent passer la CI (environ 4 min) avant fusion.
- À activer par un administrateur du dépôt, et non par l'agent (contrainte de la mission). Les commandes figurent dans `docs/runbooks/deploy.md`, section « Mise en place des protections ».
