# Runbook — Restauration complète

Cas : instance perdue, compromise, ou changement de modèle (ADR-0003). L'état du serveur est **entièrement reconstructible** : le code vient des releases GitHub, la configuration d'Ansible. Rien d'unique ne vit sur l'instance, à part les journaux.

## À conserver hors de l'instance (vérifier tous les mois)

- `infrastructure/ansible/inventories/ovh/` (hors Git) : inventaire et `vault.yml` chiffré ;
- le mot de passe du vault, dans le gestionnaire de mots de passe partagé ;
- les clés privées SSH et WireGuard de chaque développeur (sur leur poste uniquement).

## Procédure (≈ 20 min)

1. Créer une nouvelle instance Ubuntu 26.04 LTS (hors dépôt), avec la clé SSH initiale d'un développeur.
2. Dans `inventories/ovh/hosts.yml` : nouvelle IPv4, `ansible_user: ubuntu`. Dans `main.yml` : `firewall_ssh_mode: public`, `base_keep_bootstrap_user: true`.
3. `ansible-playbook -i inventories/ovh/hosts.yml playbooks/site.yml --ask-vault-pass`.
   La clé WireGuard du serveur, restaurée depuis le vault, est inchangée : les clients n'ont qu'à mettre à jour `Endpoint`.
4. Le timer installe la dernière release de chaque canal actif. Vérifier :
   `/opt/ostravon/dev/current/server/ostravon-server.x86_64 --headless -- --probe 127.0.0.1:7000`.
5. Refaire les étapes 4 et 5 de `infrastructure/README.md` (retrait de l'utilisateur d'amorçage, SSH derrière le VPN).
6. Si l'instance a été compromise : régénérer **toutes** les clés WireGuard (serveur et pairs) et les clés pré-partagées, puis faire tourner les clés SSH (`developer-access.md`).
