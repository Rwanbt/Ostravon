# ADR-0004 — Ubuntu 26.04 LTS comme distribution cible

- Statut : proposé (PR vers `dev`)
- Date : 2026-12-07
- WorkItem : #34 (remplace la cible Ubuntu 24.04 de #23)

## Contexte

L'infrastructure V1 visait Ubuntu 24.04 LTS. La cible devient **Ubuntu 26.04 LTS « Resolute Raccoon »**. Cette version change plusieurs briques utilisées par les scripts et les rôles :

- coreutils en Rust (uutils) ;
- sudo-rs ;
- OpenSSH 10 ;
- Python 3.14 ;
- systemd 259.

Les vérifications ont été faites sur un poste **Ubuntu 26.04.1 LTS** (noyau 7.0, glibc 2.43), sans instance OVH.

## Décision

Ubuntu 26.04 LTS est la seule distribution prise en charge. `playbooks/site.yml` refuse tout autre système, la CI et les builds de release tournent sur `ubuntu-26.04` (runner GitHub GA), et les métadonnées des rôles indiquent `resolute`.

## Matrice de compatibilité (vérifiée le 2026-12-07)

| Brique | 26.04 | Usage Ostravon | Vérification |
|---|---|---|---|
| Godot 4.7.2 headless (serveur exporté) | glibc 2.43 | serveur, `--probe` | export, serveur, probe et `TICK_STATS` exécutés sur ce poste ; aussi sous `systemd-run` durci |
| coreutils | **uutils 0.10** pour `sha256sum`, `readlink`, `ln`, `sort`, `cut`, `timeout`, `mktemp`, `date`… ; GNU pour `mv`, `cp`, `rm` | `ostravon-*.sh`, benchmarks | `deploy_test.sh` 45/45 ; cas limites testés à part (`sha256sum -c` sur stdin, `mv -T`, `ln -sfn`, `readlink -f`, `timeout` → 124) |
| sudo | **sudo-rs 0.2.13** (`visudo-rs`) | `/etc/sudoers.d/ostravon-admins` | `visudo -cf` accepte le fichier rendu et rejette une syntaxe invalide |
| OpenSSH | **10.2p1** | `sshd_config.d/10-ostravon.conf` | `sshd -t` du paquet 26.04 → 0 ; `sshd -T` : `permitrootlogin no`, `passwordauthentication no`, `authenticationmethods publickey`, `allowusers` |
| Python | **3.14** | interpréteur cible d'Ansible | ansible-core 2.21.7 liste `python3.14` ; `template`, `copy`, `slurp`, `apt` et `setup` exécutés contre `/usr/bin/python3.14` |
| Contrôleur Ansible | Python 3.14 (poste 26.04) ou 3.12 | `ansible-core==2.21.7`, `ansible-lint==26.11.1` | dépendances résolues pour 3.12 et 3.14 ; lint (profil production) et `--syntax-check` passent |
| systemd | **259** | trois unités | `systemd-analyze verify` sans erreur ; `security --offline` : serveur 1,5 OK, déploiement 3,8 OK (5,4 avant ce changement) |
| ufw | 0.36.2 | rôle `firewall` | paquet présent ; règles non appliquées (root requis) |
| wireguard-tools | 1.0.20250521 | rôle `wireguard` | paquet présent ; module noyau dans le 7.0 |
| unattended-upgrades, logrotate, curl, jq, tar, util-linux (`flock`, `runuser`) | présents | rôles et scripts | versions candidates vérifiées avec `apt-cache policy` |
| cosign 3.1.6 (`.deb` épinglé par SHA-256) | binaire Go statique | provenance | SHA-256 du `.deb` vérifié ; **vraie** vérification keyless `verify-blob --bundle --certificate-identity-regexp` : signature valide acceptée, fichier altéré et identité inattendue refusés |

## Problème trouvé et corrigé

cosign met en cache la racine de confiance Sigstore (TUF) dans `$HOME`. L'unité `ostravon-deploy@.service` tourne en root avec `ProtectHome=yes`, ce qui rend `/root` inaccessible (`man systemd.exec`, systemd 259). Avec un `HOME` inaccessible, cosign renvoie `failed to create TUF client` : **tous les déploiements auraient été refusés**, en 24.04 comme en 26.04. Correctif : `Environment=HOME=/var/lib/ostravon/%i/deploy`.

Le même travail a ajouté `SystemCallFilter=@system-service`, `MemoryDenyWriteExecute=yes`, `ProtectProc=invisible` et `ProcSubset=pid` à cette unité. Ces options ont été validées en exécutant `deploy_test.sh` et un vrai probe Godot sous ces restrictions. `RestrictSUIDSGID=yes` a été écarté : il faisait échouer 32 vérifications sur 45.

## Alternatives rejetées

- **Rester en 24.04** : support plus court ; la mission demande 26.04.
- **Réinstaller GNU coreutils ou sudo classique** : écart à la distribution, sans besoin mesuré, puisque les scripts fonctionnent avec uutils et sudo-rs.
- **Garder la CI en 24.04** : on n'aurait alors testé ni uutils, ni Python 3.14, ni le binaire exporté sur la distribution cible.

## Conséquences

- La disponibilité de l'image Ubuntu 26.04 chez OVHcloud Public Cloud est **supposée**, pas vérifiée (page OVH non consultable depuis l'agent). À confirmer à la création de l'instance (#32).
- L'application réelle des règles UFW et WireGuard et la convergence complète du playbook restent à vérifier sur l'instance (#32).
- uutils évolue vite. `deploy_test.sh`, exécuté en CI sur `ubuntu-26.04`, détecte une régression d'une commande utilisée par les scripts.
- actionlint 1.7 ne connaît pas encore le label `ubuntu-26.04` : il est déclaré dans `.github/actionlint.yaml`, avec la raison.
