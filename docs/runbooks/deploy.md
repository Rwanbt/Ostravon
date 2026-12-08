# Runbook — Déploiement

Le déploiement est **automatique** (ADR-0001) : fusionner dans `dev` déploie le serveur dev, fusionner dans `main` la production. Ce runbook couvre le suivi, les cas manuels et l'ouverture de la production.

## Suivre un déploiement

```bash
gh run list --workflow "Release dev" -L 3                 # release publiée ?
gh release list -L 5                                      # dev-<sha12> / v<VERSION>-<sha12>
ssh erwan@10.66.0.1
journalctl -u ostravon-deploy@dev -f                      # "provenance verified", "SHA-256 verified", "deployed …"
tail /var/log/ostravon/dev-deploy.log                     # historique
```

Messages normaux : `already current: nothing to do`, `is not newer than the installed build`, `deferring … player(s) connected`, `another deploy or rollback holds the lock`.

## Déployer tout de suite ou une release précise

```bash
sudo systemctl start ostravon-deploy@dev.service          # sans attendre le timer
sudo ostravon-deploy dev --dry-run                        # vérifie tout, n'installe rien
sudo ostravon-deploy dev --release dev-<sha12>            # release explicite (signature et canal toujours vérifiés)
```

`--release` accepte une build plus ancienne et une release bloquée : c'est le seul moyen volontaire d'y revenir.

## Redémarrage avec des joueurs connectés

Le script interroge le serveur courant (`--probe`, champ `players=`). S'il y a des joueurs, il **reporte** et le timer réessaie chaque minute. Au-delà de `OSTRAVON_MAX_DEFER_MINUTES` (30 par défaut, dans `/etc/ostravon/<canal>.env`, géré par la variable Ansible `ostravon_max_defer_minutes`), il redémarre quand même. Pour une session de test importante, gelez les déploiements :

```bash
sudo systemctl stop ostravon-deploy@dev.timer   # puis start après la session
```

Évolution possible, hors périmètre : une annonce en jeu (« redémarrage dans N min ») nécessiterait un message serveur → client, donc une modification du jeu.

## Geler un canal

```bash
sudo systemctl disable --now ostravon-deploy@stable.timer
```

## Mise en place des protections (ADR-0002, par un administrateur)

```bash
gh api -X PATCH repos/Rwanbt/Ostravon -f default_branch=dev
# Règles : Settings → Rules → Rulesets → "dev and main"
#   cible : dev, main ; PR obligatoire (1 approbation), checks CI / policy, CI / tests, CI / server-smoke,
#   pas de force-push ni de suppression, squash uniquement.
# Settings → General → Releases → Enable release immutability.
```

## Revue de sécurité avant d'ouvrir la production

- [ ] SSH uniquement via WireGuard (`sudo ufw status verbose` : aucune règle 22 hors `wg0`).
- [ ] `sshd -T | grep -E 'permitrootlogin|passwordauthentication'` → `no` et `no`.
- [ ] `systemd-analyze security ostravon@stable.service` relu (exposition « OK » ou meilleure).
- [ ] Première release `main` installée et `--probe` OK via VPN.
- [ ] Rollback `stable` testé (`docs/runbooks/rollback.md`).
- [ ] Sauvegarde de `inventories/ovh` et du mot de passe du vault vérifiée (`full-restore.md`).
- [ ] Mises à jour de sécurité automatiques actives (`systemctl status unattended-upgrades`).
- [ ] Ensuite seulement : `stable.public: true` puis relance du playbook.
