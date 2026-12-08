# Runbook — Rollback

## Automatique

Si le `--probe` échoue après une bascule (10 essais, 3 s d'intervalle), `ostravon-deploy.sh` remet `current` sur la release précédente, redémarre et ajoute la release fautive à `/var/lib/ostravon/<canal>/deploy/blocked-releases`. Le timer ne la réinstallera pas.

## Manuel (moins d'une minute)

```bash
ssh <prenom>@10.66.0.1
sudo ostravon-rollback dev            # ou stable
journalctl -u ostravon@dev -n 20      # "Ostravon server <version>+<commit>"
```

Le script échange `current` et `previous`, bloque la release quittée, redémarre et vérifie la santé. Il affiche la durée (`rollback to … done in N s`).

Le dernier commit de `dev` ou `main` reste fautif tant qu'il n'est pas corrigé. Une nouvelle release (nouveau commit) sera installée normalement. Pour réautoriser la release bloquée elle-même :

```bash
sudo ostravon-deploy dev --unblock dev-<sha12>
```

## Revenir plus loin que `previous`

```bash
ls -t /opt/ostravon/dev/releases/              # 5 releases conservées
sudo ostravon-deploy dev --release dev-<sha12> # réinstalle celle-ci (téléchargée et vérifiée à nouveau)
```
