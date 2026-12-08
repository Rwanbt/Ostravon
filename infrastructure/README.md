# Infrastructure Ostravon — de zéro à un serveur fonctionnel

Ce dossier décrit tout ce qu'il faut pour faire tourner les serveurs dédiés Ostravon sur une instance OVHcloud Public Cloud sous **Ubuntu 26.04 LTS** (ADR-0004 ; le playbook refuse toute autre distribution). Les décisions sont dans `docs/adr/0001` à `0005`, les procédures dans `docs/runbooks/`. L'ADR-0005 documente la réconciliation avec l'instance réelle et pourquoi certains réglages diffèrent du premier jet.

```text
infrastructure/
  deployment/   ostravon-deploy.sh, ostravon-rollback.sh, ostravon-common.sh
  systemd/      ostravon@.service, ostravon-deploy@.service, ostravon-deploy@.timer
  ansible/      rôles base, tuning, wireguard, firewall, ostravon, monitoring
  benchmarks/   tick-bench.sh (tick P95/P99), network-bench.sh (RTT, perte, probe)
  tests/        deploy_test.sh (déploiement et rollback contre un faux GitHub)
```

Principe (ADR-0001) : un push sur `dev` publie une pre-release signée, un push sur `main` une release stable. Le serveur **tire** les releases toutes les 60 s, vérifie la signature (provenance), le canal, le numéro de build et le SHA-256, bascule, puis contrôle la santé avec `--probe` et revient en arrière en cas d'échec. GitHub n'a aucun accès au serveur.

| Canal | Branche | Port | Utilisateur | État initial |
|---|---|---|---|---|
| `dev` | `dev` | UDP 7000, **VPN seulement** | `ostravon-dev` | actif dès la première pre-release |
| `stable` | `main` | UDP 7001, **public après revue** | `ostravon-stable` | désactivé (`enabled: false`) |

`dev` n'est jamais exposé publiquement : il se teste depuis un appareil enrôlé
dans WireGuard (`10.77.0.0/24`). Rien n'est ouvert au départ : `stable` reste
`enabled: false` **et** `public: false`. Ouvrir PROD est un geste explicite à
deux drapeaux (règle UFW puis unité) après la revue applicative et réseau.

La convergence demande le mot de passe sudo (`base_admin_sudo_mode: password`,
défaut) : `ansible-playbook … --ask-become-pass`.

## Particularités d'Ubuntu 26.04

- `sudo` est **sudo-rs** : le rôle `base` valide `/etc/sudoers.d/ostravon-admins` avec `visudo` (visudo-rs).
- La plupart des coreutils viennent de **uutils** (Rust) ; `mv`, `cp` et `rm` restent GNU. Les scripts de déploiement sont testés sur ce mélange, en CI sur `ubuntu-26.04`.
- OpenSSH 10.2, systemd 259, Python 3.14 (interpréteur cible d'Ansible).

## 0. Prérequis sur le poste d'administration

```bash
sudo apt install -y python3-venv wireguard-tools git
python3 -m venv ~/.venvs/ostravon-ansible
~/.venvs/ostravon-ansible/bin/pip install ansible-core==2.21.7 ansible-lint==26.11.1
export PATH="$HOME/.venvs/ostravon-ansible/bin:$PATH"
git clone https://github.com/Rwanbt/Ostravon.git && cd Ostravon/infrastructure/ansible
ansible-galaxy collection install -r requirements.yml -p .collections
```

Chaque développeur a sa propre clé SSH `ed25519` et sa propre paire WireGuard :

```bash
ssh-keygen -t ed25519 -C "<prenom>@ostravon"              # clé SSH (publique : ~/.ssh/id_ed25519.pub)
wg genkey | tee ~/.wg-ostravon.key | wg pubkey > ~/.wg-ostravon.pub
chmod 600 ~/.wg-ostravon.key
```

## 1. Créer l'instance (hors de ce dépôt)

L'instance est provisionnée séparément (OVHcloud, modèle selon ADR-0003). Image : **Ubuntu 26.04 LTS** (disponibilité chez OVH à confirmer à la commande). Clé SSH initiale : celle d'Erwan ou de Scott, avec l'utilisateur de l'image `ubuntu`. Notez l'IPv4 publique ; elle n'est **jamais** commitée.

## 2. Inventaire réel (hors Git)

```bash
cp -r inventories/example inventories/ovh            # inventories/ovh est ignoré par Git
rm inventories/ovh/group_vars/ostravon_servers/vault.yml
$EDITOR inventories/ovh/hosts.yml                    # ansible_host: <IPv4 publique>, ansible_user: ubuntu
$EDITOR inventories/ovh/group_vars/ostravon_servers/main.yml   # clés SSH et WireGuard publiques
wg genkey | tee /dev/stderr | wg pubkey              # paire du serveur (privée -> vault)
wg genpsk; wg genpsk                                 # une clé pré-partagée par développeur
ansible-vault create inventories/ovh/group_vars/ostravon_servers/vault.yml   # modèle : vault.example.yml
```

Gardez le mot de passe du vault dans un gestionnaire de mots de passe partagé entre Erwan et Scott. Sauvegardez `inventories/ovh/` hors du dépôt (voir `docs/runbooks/full-restore.md`).

## 3. Première convergence (SSH encore public)

```bash
ansible-playbook -i inventories/ovh/hosts.yml playbooks/site.yml --ask-vault-pass --check --diff
ansible-playbook -i inventories/ovh/hosts.yml playbooks/site.yml --ask-vault-pass
```

Résultat : comptes `erwan` et `scott` (clés seules, sudo), root et mot de passe interdits en SSH, UFW actif (22/tcp autorisé, clé seule ; 51820/udp ; 7000/udp et 7001/udp via `wg0` uniquement), WireGuard actif et vérifié, canal `dev` installé, timer actif. Le serveur démarre dès la première pre-release `dev` disponible.

## 4. Vérifier chaque accès, puis retirer l'utilisateur d'amorçage

Depuis le poste de **chaque** développeur :

```bash
ssh <prenom>@<IPv4>                   # doit fonctionner
ssh root@<IPv4>                       # doit être refusé
ssh -o PubkeyAuthentication=no <prenom>@<IPv4>   # doit être refusé (pas de mot de passe)
```

Puis passez `base_keep_bootstrap_user: false`, `ansible_user: <prenom>`, et relancez le playbook.

## 5. Passer SSH derrière le VPN (transition sans se bloquer dehors)

1. Configuration client WireGuard (exemple pour Erwan) :

   ```ini
   [Interface]
   PrivateKey = <contenu de ~/.wg-ostravon.key>
   Address = 10.77.0.2/32

   [Peer]
   PublicKey = <clé publique du serveur>
   PresharedKey = <clé pré-partagée d'Erwan>
   Endpoint = <IPv4>:51820
   AllowedIPs = 10.77.0.1/32
   PersistentKeepalive = 25
   ```

2. `sudo wg-quick up ./ostravon.conf` puis `ssh <prenom>@10.77.0.1` : la connexion doit réussir **pour les deux développeurs**.
3. Dans l'inventaire : `ansible_host: 10.77.0.1`, `firewall_ssh_mode: vpn`.
4. `ansible-playbook -i inventories/ovh/hosts.yml playbooks/site.yml --ask-vault-pass -e firewall_vpn_verified=true`

Le rôle `firewall` refuse de fermer le SSH public si la session Ansible elle-même ne passe pas par le VPN, ou sans `firewall_vpn_verified=true`. En cas de perte d'accès : console KVM/VNC d'OVH, puis `sudo ufw limit 22/tcp`.

## 6. Vérifier le déploiement

```bash
systemctl list-timers 'ostravon-deploy@*'
sudo ostravon-deploy dev --dry-run
journalctl -u ostravon-deploy@dev -n 50
journalctl -u ostravon@dev -f                  # TICK_STATS toutes les 10 s
/opt/ostravon/dev/current/server/ostravon-server.x86_64 --headless -- --probe 127.0.0.1:7000
```

## 7. Ouvrir la production (plus tard)

Après la revue de sécurité (checklist dans `docs/runbooks/deploy.md`) : `stable.enabled: true`. Le serveur ne reste alors joignable qu'en VPN pour un test interne. Ensuite `stable.public: true`, puis relance du playbook.

## Validation

| Vérification | Où | Statut |
|---|---|---|
| Tests du jeu, refus de version, probe, statistiques de tick | CI `tests` + local | vérifié |
| Export serveur + `--headless` + `--probe` + `TICK_STATS` | CI `server-smoke` | vérifié |
| Règle branche → release | CI `policy` (`check_release_triggers.py`) | vérifié |
| Déploiement, rollback, refus inter-canaux, artefact corrompu, version obsolète, report | CI `policy` (`deploy_test.sh`) | vérifié avec des doubles |
| shellcheck, actionlint, ansible-lint (production), `--syntax-check`, rendu des templates | CI `policy` + local | vérifié |
| Serveur sous durcissement systemd (seccomp, `ProtectSystem=strict`, `MemoryDenyWriteExecute`) | `systemd-run --user` local | vérifié partiellement (sans `User=`) |
| Signature cosign réelle et vérification sur le serveur | premier push sur `dev` | **NON VÉRIFIÉ** |
| Compatibilité Ubuntu 26.04 (uutils, sudo-rs, OpenSSH 10.2, Python 3.14, systemd 259, cosign) | poste 26.04.1 + CI `ubuntu-26.04` | vérifié (matrice dans ADR-0004) |
| Playbook sur Ubuntu 26.04 réel (UFW, WireGuard, sshd, utilisateurs) | instance OVH | **NON VÉRIFIÉ** |
| Budgets de tick et réseau sur l'instance | instance OVH (ADR-0003) | **NON VÉRIFIÉ** |
