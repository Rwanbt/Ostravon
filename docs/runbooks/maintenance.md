# Runbook — Maintenance courante

## Hebdomadaire (10 min, sans coupure)

```bash
ssh ostravon
systemctl --failed
systemctl list-timers 'apt-daily*' 'ostravon-deploy@*' 'ostravon-health*'
tail -5 /var/log/ostravon/health.log
df -h / /boot
sudo journalctl --disk-usage
```

Attendu : aucune unité en échec, `health.log` avec un `mem_available_mb` stable,
disque sous 80 %.

## Mensuel (20 min)

1. `sudo apt update && sudo apt list --upgradable` — vérifier qu'il ne reste que
   des paquets non-sécurité volontairement reportés.
2. `test -f /var/run/reboot-required && cat /var/run/reboot-required.pkgs` puis
   planifier le redémarrage (voir ci-dessous).
3. `sudo wg show` — un handshake récent par appareil enrôlé.
4. `sudo ufw status verbose` — comparer avec l'inventaire : 22/tcp limité,
   51820/udp, 7000/udp sur `wg0` seulement, 7001/udp seulement si PROD ouvert.
5. Espace disque et `inodes` ; purger d'anciennes releases si nécessaire
   (`/opt/ostravon/<canal>/releases` en garde 5 automatiquement).
6. Contrôle budget (docs/runbooks/budget.md).

## Redémarrage planifié

Un redémarrage coupe DEV et PROD. Ordre recommandé :

```bash
sudo systemctl stop ostravon@stable ostravon@dev          # arrêt propre
sudo systemctl restart systemd-journald                    # vider les buffers
sudo reboot
```

Après redémarrage :

```bash
systemctl is-active ssh wg-quick@wg0 ufw ostravon-health.timer
sudo wg show | head -20
systemctl status 'ostravon@*' --no-pager
sudo cat /var/lib/ostravon/monitor/latest.json
```

Les deux canaux redémarrent seuls (`Restart=on-failure`, timers
`ostravon-deploy@*` réinstallent la dernière release si besoin).

## Mises à jour automatiques

`unattended-upgrades` applique les correctifs de sécurité chaque nuit
(`apt-daily-upgrade.timer`). Le redémarrage automatique est **désactivé** :
un noyau mis à jour reste dormant jusqu'au redémarrage planifié, ce qui évite
qu'un correctif coupe une session de jeu en cours.

Vérifier l'historique :

```bash
sudo grep -h 'Packages that will be upgraded' /var/log/unattended-upgrades/unattended-upgrades.log | tail -5
```

## Ce qui n'est pas automatisé, et pourquoi

- Le redémarrage après mise à jour du noyau : il coupe les joueurs connectés.
- Le contrôle du budget OVHcloud : pas d'accès API, donc pas de mesure
  automatique fiable.
- La rotation des sauvegardes OVHcloud : gérée par OVH, rotation 7, non
  pilotable depuis l'instance.
