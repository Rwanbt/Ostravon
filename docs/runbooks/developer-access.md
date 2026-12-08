# Runbook — Ajouter ou retirer un développeur

Trois droits distincts, trois mécanismes distincts. Ne les confondez pas :

| Droit | Mécanisme | Effet |
|---|---|---|
| Accès au jeu DEV (UDP 7000) | `wireguard_peers` + `ostravon-peer` | pair VPN, donc réseau privé |
| SSH | `base_admins` (sudo) ou `base_ssh_users` (sans sudo) | shell distant |
| Élévation | `base_admins` | `sudo`, mot de passe par défaut |

Un pair WireGuard n'obtient aucun droit SSH : `wireguard_peers` seul ne crée
pas de compte. Inversement, un accès SSH ne donne pas accès au jeu.

Tout passe par l'inventaire (`inventories/ovh/`, hors Git) et le vault. Ne
modifiez jamais `authorized_keys` ni `wg0.conf` à la main.

## Ajouter un développeur joueur (VPN seulement)

1. Il génère sa paire WireGuard et transmet **la clé publique** :

   ```bash
   wg genkey | tee ~/.wg-ostravon.key | wg pubkey > ~/.wg-ostravon.pub
   chmod 600 ~/.wg-ostravon.key
   ```

2. Dans `inventories/ovh/group_vars/ostravon_servers/main.yml` :

   ```yaml
   wireguard_peers:
     - name: scott
       public_key: "<clé WireGuard publique>"
       address: 10.77.0.10/32
   ```

3. Appliquer :

   ```bash
   ansible-playbook -i inventories/ovh/hosts.yml playbooks/site.yml --ask-become-pass
   ```

   Le rôle installe `ostravon-peer` et ajoute le pair sans réécrire
   `wg0.conf` : le `[Interface]` et les clés existantes ne sont pas touchés.
   Chaque pair est appliqué individuellement avec `wg set`, qui ne coupe aucun
   tunnel et ne peut pas retirer un pair absent du fichier. Un pair déjà déclaré
   mais absent de l'interface active est réappliqué : le fichier seul ne prouve
   jamais l'enrôlement. Une clé ou une adresse déjà présente et active est un
   no-op.

## Ajouter un administrateur (SSH + sudo)

1. Il transmet sa clé SSH publique (`~/.ssh/id_ed25519.pub`).
2. Compte **et** mot de passe initial, depuis le vault :

   ```yaml
   base_admins:
     - name: scott
       ssh_public_keys: ["ssh-ed25519 AAAA... scott@ostravon"]
       # hash produit par : mkpasswd -m sha-512   (ou openssl passwd -6)
       password_hash: "$6$..."
   ```

3. Appliquer. Sans `password_hash`, la convergence **échoue volontairement** :
   avec `base_admin_sudo_mode: password`, un compte au mot de passe verrouillé
   ne pourrait jamais élever ses privilèges. Pour un accès lecture seule avant
   l'initialisation du mot de passe, utiliser `base_ssh_users` à la place.

Le rechargement des clés est exclusif : les clés non déclarées du compte sont
retirées. Le rechargement de WireGuard se fait par `wg syncconf`.

## Retirer un accès

1. Supprimer l'entrée de `base_admins` / `base_ssh_users` / `wireguard_peers`.
2. Ajouter le nom à `base_revoked_users` (ou `base_deleted_users` pour supprimer
   le compte). Retirer une entrée de `base_admins` **ne suffit pas** : le compte
   resterait dans le groupe `sudo` avec ses anciennes clés.

   ```yaml
   base_revoked_users: [scott]
   ```

3. Appliquer. La révocation supprime `authorized_keys`, retire le compte du
   groupe `sudo` et verrouille son mot de passe. Pour le VPN, `ostravon-peer`
   retire le pair (voir ci-dessous).

```bash
sudo ostravon-peer remove scott          # pair VPN, appliqué par wg syncconf
sudo ostravon-peer list                  # pairs déclarés (PSK masquée)
```

4. Si le départ est contraint (poste perdu, vol), considérer la clé comme
   compromise : révoquer aussi côté GitHub et changer les secrets du dépôt.

## Vérifier

```bash
ssh <prenom>@10.77.0.1            # doit fonctionner via le VPN
ssh root@10.77.0.1                # doit être refusé
sudo wg show                      # un handshake récent par appareil
sudo ostravon-peer check scott <clé-publique> 10.77.0.10/32 --live   # 0 si déclaré et actif
```

`check` sans `--live` ne lit que le fichier ; `--live` interroge aussi `wg show`
et échoue si le pair n'est pas réellement porté par l'interface.

Une clé pré-partagée par pair reste possible (`vault_wireguard_preshared_keys`)
en mode `managed` ; elle est optionnelle, le tunnel existant d'Erwan n'en utilise
pas et reste compatible.
