# ADR-0005 — Réconciliation de l'infrastructure versionnée avec l'instance réelle

- Statut : proposé (PR vers la pile `feat/infra-v1`)
- Date : 2026-12-07
- WorkItem : #23 (infrastructure V1)

## Contexte

Les rôles et les runbooks de la pile `feat/infra-v1-*` ont été écrits avant que
l'instance OVHcloud n'existe. L'audit du 2026-12-07 sur `ostravon-eu-01`
(Strasbourg SBG7, d2-8, Ubuntu 26.04.1, noyau 7.0.0-48) montre cinq écarts
entre le dépôt et la machine. Appliquer les rôles tels quels aurait soit cassé
un accès, soit réécrit une configuration qui fonctionne.

| Sujet | Dépôt (avant) | Instance réelle |
|---|---|---|
| Réseau VPN | `10.66.0.0/24` | `10.77.0.0/24`, serveur `10.77.0.1/24`, MSI `10.77.0.2/32` |
| Exposition des canaux | `dev` public (7000), `stable` VPN (7001) | aucun canal ouvert ; consigne : `dev` **VPN seul**, `prod` public **après validation** |
| Sudo | `NOPASSWD:ALL` pour tous les admins | `erwan` dans `sudo`, mot de passe Linux demandé |
| Drop-in sshd | `/etc/ssh/sshd_config.d/10-ostravon.conf` | `00-ostravon-hardening.conf` (créé à la main, chargé en premier) |
| Politique de mises à jour | `20auto-upgrades` seul | `20auto-upgrades` **et** `99-ostravon-auto-upgrades` |

Le réseau VPN privé OVH (`10.42.0.0/24`, `ens4`) est distinct : il ne doit pas
être confondu avec le tunnel WireGuard.

## Décision

1. **Le VPN garde son plan d'adressage réel** `10.77.0.0/24`. Le dépôt est
   aligné (`wireguard_address: 10.77.0.1/24`, pairs `10.77.0.2-10`) ; aucune clé
   n'est régénérée.
2. **`wireguard_config_mode`** : le rôle accepte `managed` (il possède
   `wg0.conf`, réécrit depuis le vault) ou `existing` (les clés préexistent ; le
   rôle vérifie les fichiers, le mode `0600` et le service). L'instance réelle
   est en `existing` jusqu'à migration des clés dans le vault. Passer à
   `managed` sans vault complet supprimerait tous les appareils enrôlés.
3. **Exposition des canaux inversée** par rapport au premier jet, et rien
   d'ouvert : `dev` est `public: false` (UDP 7000 via `wg0` uniquement) et
   `stable` est `public: false` **et** `enabled: false`. Ouvrir PROD est un
   geste explicite à deux drapeaux (`public: true` pour la règle UFW,
   `enabled: true` pour l'unité), effectué seulement après la revue applicative
   et réseau.
4. **Sudo reste à mot de passe.** `base_admin_sudo_mode: password` est la valeur
   par défaut ; `nopasswd` existe mais doit être un choix explicite, car il
   supprime la seconde barrière derrière la clé SSH. Conséquence opérationnelle :
   une convergence Ansible demande `--ask-become-pass`.
5. **Un seul propriétaire par fichier de configuration** : le rôle gère
   `00-ostravon-hardening.conf` (le nom déjà chargé en premier) et supprime
   `10-ostravon.conf` s'il existe ; la politique de mises à jour est consolidée
   dans `20auto-upgrades` et `99-ostravon-auto-upgrades` est retiré.
6. **`become_flags: -H -S`** dans `ansible.cfg`. Ubuntu 26.04 fournit sudo-rs
   0.2.13, qui refuse l'authentification par mot de passe dès que `-n` est
   présent (« interactive authentication is required ») et ne lit stdin qu'avec
   `-S`. La valeur par défaut d'Ansible (`-H -S -n`) ne peut donc jamais
   fonctionner ; la première convergence a échoué dessus avant correction.
7. **SSH public en `allow`, jamais en `limit`.** `ufw limit` plafonne à 6
   connexions par 30 s et par source ; Ansible en ouvre une par tâche et le
   client OpenSSH de Windows n'implémente pas le multiplexage. Deux
   convergences ont été coupées en pleine exécution par ce plafond, sans
   verrouillage durable (la règle `wg0` n'est pas limitée). La protection
   reste l'authentification par clé seule, `MaxAuthTries 3` et
   `LoginGraceTime 30`. Les convergences d'administration passent désormais
   par `10.77.0.1`, où la règle `wg0` est une autorisation simple.
6. **Optimisations mesurées, pas copiées** : l'audit ne montre ni pression
   mémoire, ni pression CPU/IO, ni vol CPU significatif (271 jiffies de steal
   sur ~1,18 M d'inactivité depuis le démarrage). Seules trois mesures sont
   retenues, chacune avec son motif :
   - fichier d'échange de 2 Gio (aucun swap aujourd'hui) comme coussin anti-OOM,
     et non comme mémoire de travail ;
   - `vm.swappiness = 10` pour que le noyau ne recycle pas les pages anonymes
     du serveur de jeu tant qu'il reste de la mémoire disponible ;
   - plafond journald `200M` : `/var/log` est le seul écrivain non borné.
   Aucune valeur de `net.core.*` n'est abaissée ; `rmem_max`/`wmem_max` déjà à
   4 Mio sont seulement réaffirmés. `LimitNOFILE=4096` du service reste jugé
   suffisant pour quelques centaines de sockets UDP.
7. **Monitoring natif** : un `oneshot` + timer de 60 s écrit une ligne JSON
   (charge, steal, mémoire disponible, swap, disque, âge du handshake
   WireGuard, unités en échec, version déployée) dans
   `/var/log/ostravon/health.log`, et sort en code 1 au franchissement d'un
   seuil pour apparaître dans `systemctl --failed`. Aucun port d'écoute, aucune
   stack d'observabilité à administrer.
8. **Ansible depuis WSL sans copier la clé** : le client OpenSSH de Windows est
   utilisé via un pont (`ssh_executable`) ; l'agent Windows fournit la clé. Un
   wrapper retire `ControlPath`/`ControlMaster`, que le client Windows
   n'implémente pas. La clé privée ne quitte jamais le profil Windows.

## Alternatives rejetées

- **Aligner le serveur sur `10.66.0.0/24`** : casse tous les appareils déjà
  enrôlés et le tunnel qui sert d'accès de secours.
- **Passer `dev` en public** : contredit la consigne de séparation et expose un
  binaire non validé.
- **`NOPASSWD` généralisé** : supprime la protection contre une clé volée.
- **Copier la clé privée dans WSL** : duplique un secret hors de son support
  prévu.
- **zram** : consomme du CPU et de la RAM sur une machine à 4 vCPU partagés
  dont le budget de tick est déjà surveillé ; un fichier d'échange dormant est
  plus prévisible.

## Conséquences

- Une convergence réelle demande le mot de passe sudo (un seul prompt par run).
- La fermeture du SSH public reste bloquée tant que `firewall_vpn_verified` et
  la procédure de récupération OVHcloud ne sont pas validés : le garde-fou
  existant refuse la transition.
- Le passage à `wireguard_config_mode: managed` est un travail séparé
  (migration des clés vers `ansible-vault`).
- `dev` n'est atteignable que par le VPN : les tests multijoueurs hors VPN
  passent par `ssh ostravon` ou par un client WireGuard enrôlé.

## Amendement — enrôlement, droits et révocation (2026-12-08)

La revue du commit `f14940c` a montré qu'un mode `existing` correctement
vérifié ne suffisait pas : il ne savait pas **appliquer** `wireguard_peers`.

1. **Enrôlement additif** : `infrastructure/scripts/ostravon-peer.sh` ajoute ou
   retire un bloc `[Peer]`, jamais le `[Interface]`. Sauvegarde avant écriture,
   application d'un ajout par `wg set` sur le seul pair concerné (aucun tunnel
   coupé, aucun autre pair retiré) et d'un retrait par `wg syncconf`. Un pair
   déclaré dans le fichier mais absent de l'interface active est réappliqué :
   le fichier n'est pas la preuve de l'enrôlement. Refus des doublons de nom, de
   clé et d'adresse, idempotence, PSK masquée dans `list`. Le rôle l'utilise en
   mode `existing` ; `peer_test.sh` le vérifie sans root, sans clé réelle et
   avec un `wg` simulé pour couvrir la dérive fichier/interface.
2. **PSK optionnelle** : le mode `managed` exigeait une PSK par pair alors que
   le tunnel existant n'en a pas. La PSK devient facultative, ce qui rend la
   migration vers `managed` compatible avec l'existant.
3. **Trois droits distincts** : `wireguard_peers` (jeu DEV), `base_ssh_users`
   (SSH sans sudo), `base_admins` (SSH + sudo). Aucun ne donne les autres.
4. **Révocation effective** : retirer une entrée de `base_admins` laissait les
   clés, le groupe `sudo` et les privilèges. `base_revoked_users` supprime
   `authorized_keys`, retire du groupe `sudo` et verrouille le mot de passe ;
   `base_deleted_users` supprime le compte. Un administrateur à sudo par mot de
   passe dont le hash est verrouillé est refusé : sinon le compte ne pourrait
   jamais élever ses privilèges.

Priorité CPU : `CPUWeight` 200 pour STABLE, 50 pour DEV — un partage relatif,
sans quota dur ni plafond mémoire, la consommation d'une partie n'étant pas
encore mesurée.