# Runbook — Intégrer un développeur et ses appareils

S'applique à Erwan, Scott, et à tout appareil futur (PC fixe, Xiaomi 14 Ultra,
Linux en dual boot). Chaque personne a **sa** clé SSH et **sa** paire
WireGuard ; aucune clé n'est partagée entre personnes ni entre appareils.

Plan d'adressage réservé (`10.77.0.0/24`) :

| Appareil | Adresse VPN |
|---|---|
| Serveur | `10.77.0.1` |
| MSI Windows (Erwan) | `10.77.0.2` |
| MSI Ubuntu (Erwan) | `10.77.0.3` |
| PC fixe (Erwan) | `10.77.0.4` |
| Xiaomi 14 Ultra (Erwan) | `10.77.0.5` |
| PC Scott | `10.77.0.10` |

## 1. Le développeur génère ses clés (sur son poste)

```bash
ssh-keygen -t ed25519 -C "<prenom>-ostravon"          # clé SSH, avec phrase secrète
wg genkey | tee ~/.wg-ostravon.key | wg pubkey > ~/.wg-ostravon.pub
chmod 600 ~/.wg-ostravon.key
```

Il transmet **uniquement** les deux clés publiques : le contenu de
`~/.ssh/id_ed25519.pub` et de `~/.wg-ostravon.pub`. La clé privée SSH et la clé
privée WireGuard ne sortent jamais de son poste.

## 2. L'administrateur enrôle (poste d'administration)

Dans `infrastructure/ansible/inventories/ovh/group_vars/ostravon_servers/main.yml`
(fichier hors Git) :

```yaml
base_admins:
  - name: scott
    ssh_public_keys:
      - "ssh-ed25519 AAAA... scott-ostravon"
wireguard_peers:
  - name: scott
    public_key: "<clé WireGuard publique>"
    address: 10.77.0.10/32
```

Puis la clé pré-partagée dans le vault, et la convergence :

```bash
wg genpsk                       # une clé pré-partagée par pair
ansible-vault edit inventories/ovh/group_vars/ostravon_servers/vault.yml
ansible-playbook -i inventories/ovh/hosts.yml playbooks/site.yml --ask-become-pass
```

Une convergence réelle demande le mot de passe sudo : le rôle `base` conserve la
politique de `sudo` de la distribution (`base_admin_sudo_mode: password`).

L'ajout d'un pair est appliqué par `wg set` sur le seul pair concerné : aucun
tunnel existant n'est coupé et un pair déclaré mais absent de l'interface active
est réappliqué. Le retrait utilise `wg syncconf` pour faire disparaître le pair
de l'interface sans toucher aux autres.

## 3. Le développeur configure son poste

### Windows

```powershell
# Client WireGuard : importer un tunnel
#   [Interface] PrivateKey = <sa clé privée> ; Address = 10.77.0.10/32
#   [Peer] PublicKey = <clé publique serveur> ; PresharedKey = <PSK>
#          Endpoint = <IPv4 publique>:51820 ; AllowedIPs = 10.77.0.1/32
#          PersistentKeepalive = 25
```

Créer `%USERPROFILE%\.ssh\config` (sans extension `.txt`, encodage UTF-8 sans BOM) :

```ssh-config
Host ostravon
    HostName 10.77.0.1
    User <prenom>
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
    StrictHostKeyChecking yes

Host ostravon-public
    HostName <IPv4 publique>
    User <prenom>
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
    StrictHostKeyChecking yes
```

Pour `ostravon`, ajouter `HostKeyAlias <IPv4 publique>` afin de réutiliser
l'empreinte déjà connue du serveur. Charger la clé une fois par session :

```powershell
Set-Service ssh-agent -StartupType Automatic   # une seule fois, en administrateur
Start-Service ssh-agent
ssh-add "$HOME\.ssh\id_ed25519"                # demande la phrase secrète
ssh ostravon hostname                          # doit répondre ostravon-eu-01
```

Permissions attendues sur `%USERPROFILE%\.ssh` : héritage désactivé, seuls
l'utilisateur, `SYSTEM` et `Administrateurs` en contrôle total.

### Linux / macOS

```bash
mkdir -p ~/.ssh && chmod 700 ~/.ssh
chmod 600 ~/.ssh/id_ed25519
cat >> ~/.ssh/config <<'EOF'
Host ostravon
    HostName 10.77.0.1
    User <prenom>
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
    StrictHostKeyChecking yes
EOF
eval "$(ssh-agent -s)" && ssh-add ~/.ssh/id_ed25519
ssh ostravon hostname
```

### Android (Xiaomi 14 Ultra)

L'application officielle WireGuard importe le même fichier de tunnel. Aucun
client SSH n'est nécessaire sur le téléphone : il sert à tester le jeu sur le
canal `dev` (UDP 7000 via le VPN). Vérifier après import que le handshake passe
(`Dernier handshake` non vide) avant de lancer le jeu.

## 4. Vérifier puis retirer l'accès d'amorçage

Depuis le poste de **chaque** administrateur :

```bash
ssh <prenom>@<IPv4 publique>        # doit fonctionner
ssh root@<IPv4 publique>            # doit être refusé
ssh -o PubkeyAuthentication=no <prenom>@<IPv4 publique>   # doit être refusé
ssh <prenom>@10.77.0.1              # doit fonctionner via le VPN
```

Quand les deux administrateurs ont validé les deux chemins, passer
`base_keep_bootstrap_user: false` et relancer la convergence. Le compte
`ubuntu` disparaît alors des `AllowUsers`.

## 5. Révoquer un accès

1. Retirer l'entrée de `base_admins`, de `wireguard_peers` et du vault.
2. Relancer la convergence : `authorized_key` est exclusif (les autres clés du
   compte restent, la sienne disparaît) et `wg syncconf` supprime le pair.
3. Vérifier : `sudo wg show wg0` ne liste plus la clé publique retirée.
4. Si le départ est contraint (poste perdu, vol), considérer la clé comme
   compromise : révoquer **aussi** côté GitHub et changer les secrets du dépôt.
