# Runbook — Budget OVHcloud

Plafond : **50 € TTC par mois** de crédits Holberton. Aucun service payant
supplémentaire sans autorisation explicite.

## Ce qui est facturé

| Poste | Montant | Source |
|---|---|---|
| Instance Discovery d2-8 (SBG7), facturation mensuelle | 22,571 € HT | relevé OVH fourni par Erwan, **non revérifié par l'agent** |
| Sauvegardes automatiques locales (rotation 7) | **variable, inconnu** | volume dépendant du stockage utilisé |
| IP publique Basic | inclus | — |

Taxes exclues du 22,571 € HT : le coût TTC réel se situe au-dessus. Aucun autre
service (Object Storage, Load Balancer, gateway privée payante, IP
supplémentaire) n'est activé.

## Règles

1. Aucun service payant ne s'active sans accord écrit d'Erwan **et** de Scott.
2. Les sauvegardes sont la seule ligne variable : surveiller leur consommation
   mensuelle et garder au moins 15 € de marge sous le plafond.
3. GitHub Actions reste dans le quota gratuit du dépôt public. Le déploiement
   en pull n'utilise que des requêtes API anonymes avec ETag (une réponse 304
   ne compte pas dans la limite), donc pas de runner payant.
4. Interdiction d'ajouter un stockage objet pour les sauvegardes de jeu avant
   d'avoir chiffré le besoin et le coût.

## Vérification mensuelle (5 min)

Depuis l'espace client OVHcloud (aucun accès API fourni à l'agent) :

- [ ] Consommation du mois en cours et projection en fin de mois.
- [ ] Taille occupée par les sauvegardes automatiques.
- [ ] Aucune ressource non prévue (snapshot manuel, IP flottante, volume).
- [ ] Si la projection dépasse 40 € : réduire la rétention des sauvegardes
      ou contacter le support avant la facturation.

Le coût ne peut pas être vérifié depuis le serveur : il n'existe pas d'accès API
OVHcloud configuré, et en créer un serait un secret supplémentaire. Tant que ce
n'est pas le cas, ce contrôle reste manuel et sa fréquence est la seule garantie.
