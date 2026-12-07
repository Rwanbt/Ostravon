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
