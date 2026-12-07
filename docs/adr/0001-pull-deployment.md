# ADR-0001 — Déploiement en pull : `dev` → serveur dev, `main` → production

- Statut : proposé (PR vers `dev`, à valider par Erwan et Scott)
- Date : 2026-12-07
- WorkItem : #23

## Contexte

Le serveur dédié Godot (ENet, simulation 60 Hz, autorité serveur) doit tourner sur une instance OVHcloud Public Cloud sous Ubuntu 26.04 LTS (ADR-0004). Deux développeurs poussent sur `dev` et `main`. Chaque push sur ces branches doit être déployé, quel qu'en soit l'auteur. GitHub Actions ne doit jamais avoir d'accès SSH au serveur.

## Décision

| Branche | CI | Release | Déploiement |
|---|---|---|---|
| `dev_erwan`, `dev_scott`, `feat/*`, autres | `ci.yml` | aucune | aucun |
| `dev` | `ci.yml` via `release-dev.yml` | pre-release `dev-<sha12>` (10 conservées) | canal `dev`, UDP 7000 |
| `main` | `ci.yml` via `release-stable.yml` | release immuable `v<VERSION>-<sha12>` | canal `stable`, UDP 7001 |
| tag `v<VERSION>` sur `main` | idem | release nommée `v<VERSION>` | canal `stable` |

1. **Pull.** Sur le serveur, `ostravon-deploy@<canal>.timer` lance `ostravon-deploy.sh <canal>` toutes les 60 s. Le script interroge l'API GitHub Releases (requête conditionnelle ETag, qui ne compte pas dans la limite anonyme quand elle reçoit un 304) et ne fait que des téléchargements sortants.
2. **La CI conditionne la release.** `release-dev.yml` et `release-stable.yml` appellent `ci.yml` (`workflow_call`), puis `release-publish.yml`. Comme `ci.yml` ignore `dev` et `main` sur `push`, la CI ne tourne pas deux fois. `workflow_run` a été écarté : ce déclencheur s'exécute sur la branche par défaut du dépôt (aujourd'hui `feat/p0641-arsenal-hotfix`), pas sur la branche poussée.
3. **Provenance.** `manifest.json` (canal, release_id, version, commit, ref, auteur, date, numéro de build, SHA-256 et taille de chaque archive) est signé sans clé par cosign, via l'OIDC GitHub. L'identité du certificat est `…/.github/workflows/release-publish.yml@<ref>`. Le serveur exige :
   - canal `dev` : `@refs/heads/dev` ;
   - canal `stable` : `@refs/heads/main` ou `@refs/tags/v<x.y.z>`.

   Une build `dev`, d'une branche perso ou d'un fork ne peut donc jamais être installée en production, même si une release est publiée à la main.
4. **Contrôles du manifeste** : canal, ref, `release_id` égal au tag, nom de l'archive serveur, SHA-256, archive limitée à `server/`.
5. **Pas de retour en arrière silencieux.** Une build dont le numéro n'est pas strictement supérieur à celui de la release courante n'est jamais installée automatiquement : c'est le cas d'une relance de vieux workflow ou d'une release publiée dans le désordre.
6. **Pas de réinstallation d'une version fautive.** Toute release qui a déclenché un rollback, automatique ou manuel, est inscrite dans `/var/lib/ostravon/<canal>/deploy/blocked-releases`. Seul `ostravon-deploy.sh <canal> --unblock <id>` la réautorise.
7. **Santé indépendante des places de joueurs.** Le serveur réserve deux connexions ENet en plus des deux places de joueurs. `--probe` est traité par la porte de version sans prendre de place et répond avec la version, le canal et le nombre de joueurs. Le probe sert au déploiement (succès ou rollback), au diagnostic et à la CI.
8. **Redémarrage avec des joueurs.** Si le probe du serveur courant signale des joueurs connectés, le redémarrage est **différé** (le timer réessaie chaque minute), au plus `OSTRAVON_MAX_DEFER_MINUTES` (30 par défaut), puis forcé. Aucun message n'est envoyé en jeu, car le gameplay n'est pas modifié. Une annonce en jeu reste une évolution possible, décrite dans le runbook deploy.
9. **Isolation.** Chaque canal a son utilisateur système (`ostravon-dev`, `ostravon-stable`), son arborescence, son fichier d'environnement et ses unités. Le script de déploiement tourne en root dans un bac à sable systemd, mais le probe s'exécute sous l'utilisateur du canal.
10. **Production fermée par défaut.** Dans l'inventaire, `stable` est `enabled: false` et `public: false`. Son port n'est alors ouvert qu'à travers WireGuard. Il ne s'ouvre au public qu'après une revue de sécurité (voir ADR-0002 et `infrastructure/README.md`).

Arborescence :

```text
/opt/ostravon/<canal>/releases/<id>/   release extraite + manifest.json + bundle sigstore (root, lecture seule)
/opt/ostravon/<canal>/current          -> releases/<id>   (bascule atomique)
/opt/ostravon/<canal>/previous         -> releases/<id>
/etc/ostravon/<canal>.env              OSTRAVON_CHANNEL, OSTRAVON_PORT, OSTRAVON_REPOSITORY, …
/var/lib/ostravon/<canal>/deploy/      état du déploiement (ETag, liste bloquée, report), root 0700
/var/lib/ostravon/<canal>/game/        user:// du serveur, ostravon-<canal> 0700
/var/log/ostravon/<canal>-deploy.log   historique (logrotate)
```

## Alternatives rejetées

- **Push par SSH depuis GitHub Actions** : une clé capable d'écrire en production serait stockée chez GitHub, et le serveur exposerait SSH à Internet. Rejeté par la contrainte de la mission.
- **`workflow_run` après la CI** : il s'exécute sur la branche par défaut et rend l'identité de signature ambiguë.
- **SHA-256 seul** : il ne prouve pas l'origine, puisque quiconque peut publier une release cohérente avec ses propres sommes. D'où la signature cosign liée au workflow et à la ref.
- **Watchtower ou un registre de conteneurs** : couche supplémentaire sans besoin établi pour un binaire Godot autonome.

## Conséquences

- Un push sur `dev` ou `main` arrive en ligne environ 1 min après la fin de la release, sauf si des joueurs sont connectés.
- cosign doit être installé sur le serveur (rôle Ansible `ostravon`, `.deb` épinglé par SHA-256). La première vérification télécharge la racine de confiance Sigstore (TUF) : le serveur a besoin d'un accès HTTPS sortant.
- Les signatures n'ont pas encore été vérifiées contre une vraie release : la première aura lieu au premier push sur `dev` après fusion. Voir « NON VÉRIFIÉ » dans `infrastructure/README.md`.
- Un client d'une autre version que le serveur est refusé proprement (« Version incompatible »). Les signatures RPC de `ArenaVersionGate` constituent le seul contrat réseau stable entre versions.
