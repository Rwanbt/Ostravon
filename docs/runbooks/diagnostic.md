# Runbook — Diagnostic

## Le serveur répond-il ?

```bash
# Depuis le serveur (indépendant des places de joueurs) :
/opt/ostravon/dev/current/server/ostravon-server.x86_64 --headless -- --probe 127.0.0.1:7000
# PROBE OK server=<version> channel=dev players=<n> …  → sain (code 0)
# PROBE FAIL incompatible …                              → binaire du probe d'une autre version
# PROBE FAIL no answer …                                 → serveur arrêté, bloqué ou port filtré (code 1)
```

## État des services

```bash
systemctl status ostravon@dev ostravon-deploy@dev.timer
journalctl -u ostravon@dev -n 100 --no-pager
journalctl -u ostravon-deploy@dev -n 100 --no-pager
readlink /opt/ostravon/dev/current /opt/ostravon/dev/previous
cat /var/lib/ostravon/dev/deploy/blocked-releases
```

| Symptôme | Cause probable | Action |
|---|---|---|
| `ostravon@dev` inactif, « condition failed » | aucune release installée | `sudo systemctl start ostravon-deploy@dev` |
| `signature … does not come from release-publish.yml on the dev ref` | release publiée hors workflow ou depuis une autre branche | ne pas contourner ; vérifier la release sur GitHub |
| `SHA-256 mismatch` | téléchargement corrompu ou fichier modifié | le timer réessaie ; si persistant, la release est suspecte |
| `GitHub answered 304 but no cached release list` | état local effacé | `sudo rm /var/lib/ostravon/dev/deploy/releases.etag` |
| HTTP 403 de l'API | limite anonyme atteinte | renseigner `vault_ostravon_github_token` (jeton fine-grained en lecture seule) |
| `deferring … player(s)` en boucle | joueurs connectés | normal jusqu'à 30 min (voir `deploy.md`) |
| `Restart=on-failure` en boucle, `start-limit-hit` | crash au démarrage | `journalctl -u ostravon@dev`, puis `ostravon-rollback dev` |

## Performance

```bash
journalctl -u ostravon@dev -g TICK_STATS -n 30 --no-pager
# budget=exceeded → P95 > 12 ms ou P99 > 16,67 ms sur la fenêtre de 10 s
top -p "$(systemctl show -p MainPID --value ostravon@dev)"
```

Comparer avec `infrastructure/benchmarks/tick-bench.sh` (ADR-0003). Une dégradation qui touche les deux canaux à la fois indique une saturation de l'instance ; sur un seul canal, plutôt la release.

## Clients refusés

Le serveur journalise `Peer <id> refused: client version 'X', server version 'Y'.`. Le client affiche « Version incompatible : client X, serveur Y. ». Les joueurs doivent utiliser le client de la même release (artefacts `ostravon-fps-sandbox-<version>+<commit>-linux|windows.zip`).

## Réseau

```bash
sudo ufw status verbose
sudo wg show
sudo ss -ulpn | grep -E ':(7000|7001|51820)'
infrastructure/benchmarks/network-bench.sh <hôte> 7000 <binaire>     # depuis un poste joueur
```

## Indisponibilité du dépôt TUF Sigstore

Si Cosign indique `tuf refresh failed` (par exemple HTTP 403 du CDN
`tuf-repo-cdn.sigstore.dev`), la release doit rester bloquée tant que sa
signature n'a pas été vérifiée. Un HTTP 403 GitHub API est un problème distinct.

Le déploiement tente toujours d'abord la vérification en ligne. En dépannage,
un administrateur peut provisionner un fichier de confiance Sigstore validé par
TUF depuis une machine dont l'accès au CDN fonctionne :

1. Utiliser une installation Cosign approuvée, de même version que le serveur.
   Dans un répertoire HOME de travail protégé, exécuter `cosign initialize`
   avec le dépôt TUF officiel et la racine intégrée au binaire. Vérifier la
   réussite de l'initialisation et la présence du fichier
   `.sigstore/root/tuf-repo-cdn.sigstore.dev/targets/trusted_root.json`.
2. Relever l'expiration signée du fichier `timestamp.json` dans le même dépôt
   de métadonnées (et contrôler également les expirations de root, snapshot et
   targets). Utiliser la plus rapprochée de ces expirations. Ne pas inventer
   une date de validité ni récupérer un fichier de confiance brut non validé
   par TUF.
3. Transférer le fichier validé via SSH authentifié, comparer son SHA-256 des
   deux côtés puis l'installer sous `/etc/ostravon/sigstore-trusted-root.json`
   avec propriétaire root et mode 0644. Préserver une sauvegarde précédente.
4. Ajouter un drop-in explicite, réservé au canal concerné, avec
   `sudo systemctl edit ostravon-deploy@dev.service` :

   ```ini
   [Service]
   Environment=OSTRAVON_TRUSTED_ROOT=/etc/ostravon/sigstore-trusted-root.json
   Environment=OSTRAVON_TRUSTED_ROOT_EXPIRES=DATE_UTC_ISO_8601_VERIFIEE
   ```

5. Recharger systemd, tester le déploiement et contrôler le journal. Ce mode
   ne s'active que sur une erreur de rafraîchissement TUF, et vérifie toujours
   le bundle, l'issuer, l'identité de workflow, le canal et le SHA-256 de
   l'archive. Une signature invalide, une racine absente ou expirée ne doivent
   jamais être contournées. Renouveler la confiance avant son expiration si le
   CDN reste inaccessible ; supprimer le drop-in temporaire et la racine de
   secours après retour durable de l'accès normal. Documenter le changement
   dans l'inventaire opérationnel ; ne jamais désactiver Cosign.

## Monitoring

`sudo cat /var/lib/ostravon/monitor/latest.json` contient exactement le dernier
échantillon JSON ; `sudo tail /var/log/ostravon/health.log` conserve l'historique.
Une unité en échec déclenche une alerte, mais le collecteur s'exclut de son
propre inventaire d'unités en échec pour pouvoir revenir à l'état sain une fois
l'incident corrigé. Les erreurs de collecte, d'écriture ou de seuil ne sont pas
ignorées. La valeur `deployed_dev: "none"` signifie qu'aucune release valide
n'est liée par current. Le retour à zéro erreur ne suffit pas à valider le jeu :
contrôler le probe ENet et l'état du processus dédié.

## Erreur systemd 200/CHDIR au démarrage du serveur dédié

Le processus de jeu est exécuté sous le compte de son canal, pas sous root.
Vérifier tous les répertoires parents avec
`sudo namei -l /var/lib/ostravon/dev/game` et le compte effectif avec
`sudo runuser -u ostravon-dev -- test -w /var/lib/ostravon/dev/game`.

Le rôle Ansible crée explicitement le parent commun root:root (0711, traversée
sans listage), puis chaque parent de canal root:ostravon-<canal> (0710, traversée
limitée au groupe du canal). Les répertoires game et probe restent privés (0700,
propriété du compte du canal), et deploy reste root:root 0700. Ne pas utiliser
chmod récursif ni lancer Godot comme root. La convergence teste l'accès en
écriture au jeu et au probe sous le compte réel. Après réparation, contrôler
le processus, le probe ENet et l'état du monitoring avant de débloquer une
release précédemment refusée.

En cas d'échec de démarrage ou de probe de la toute première release, la
release est bloquée, le processus est arrêté et le lien current est retiré :
une release défectueuse ne doit pas empêcher le prochain démarrage.
