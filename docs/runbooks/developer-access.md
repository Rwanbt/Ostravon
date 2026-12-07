# Runbook — Ajouter ou retirer un développeur

Tout passe par l'inventaire Ansible (`inventories/ovh/`, hors Git) et le vault. Ne modifiez jamais `authorized_keys` ni `wg0.conf` à la main : Ansible les remplace (`exclusive: true`).

## Ajouter

1. Le nouveau développeur génère ses clés (README, étape 0) et transmet ses deux clés **publiques**.
2. `main.yml` :
   ```yaml
   base_admins:
     - name: <prenom>
       ssh_public_keys: ["ssh-ed25519 AAAA… <prenom>@ostravon"]
   wireguard_peers:
     - name: <prenom>
       public_key: "<clé WireGuard publique>"
       address: 10.66.0.<n>/32        # adresse libre
   ```
3. `wg genpsk`, puis `ansible-vault edit …/vault.yml` → `vault_wireguard_preshared_keys.<prenom>`.
4. `ansible-playbook -i inventories/ovh/hosts.yml playbooks/site.yml --ask-vault-pass`.
   WireGuard est rechargé (`wg syncconf`) sans couper les tunnels existants.
5. Envoyer au développeur, par un canal chiffré : clé publique du serveur, clé pré-partagée, adresse VPN.
6. Il vérifie `ssh <prenom>@10.66.0.1`.

## Retirer

1. Supprimer ses entrées de `base_admins`, `wireguard_peers` et du vault.
2. Relancer le playbook : la clé SSH et le pair WireGuard disparaissent. **Le compte Unix reste** (ses fichiers sont conservés) mais sans clé ; pour le supprimer : `sudo userdel -r <prenom>`.
3. Si la personne avait accès au mot de passe du vault : le changer (`ansible-vault rekey`) et régénérer les clés pré-partagées des autres pairs.
4. Vérifier : `sudo wg show` (pair absent), `sudo cat /home/<prenom>/.ssh/authorized_keys` (vide).
