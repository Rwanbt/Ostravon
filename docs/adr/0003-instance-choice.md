# ADR-0003 — Choix de l'instance OVHcloud (d2-8, b2-7, c2-7)

- Statut : **proposé, décision en attente de mesures sur instance réelle**
- Date : 2026-12-07
- WorkItem : #23

## Contexte

Le serveur simule à 60 Hz. Budgets par tick : P95 ≤ 12 ms et P99 ≤ 16,67 ms. Le processus Godot est essentiellement **mono-thread** pour la simulation : la fréquence et la régularité d'un cœur comptent davantage que le nombre de vCPU. Deux canaux (dev, plus tard stable) partagent la même machine.

Mesure de référence (poste de dev sous Ubuntu 26.04.1, pas OVH), `infrastructure/benchmarks/tick-bench.sh`, serveur exporté et 2 clients headless, 40 s :

```text
Machine: 16 vCPU, AMD Ryzen 7 2700 Eight-Core Processor
clients in game: 2
windows=3 worst_p95_ms=0.868 worst_p99_ms=1.019 max_ms=1.496
```

Le tick coûte environ 1 ms sur un cœur de bureau. La marge sur le budget est donc large, et l'écart entre instances se jouera sur la **gigue** (vCPU partagés ou dédiés) plus que sur la moyenne.

## Candidats

Caractéristiques à **confirmer** sur la page OVHcloud au moment de la commande (non vérifiées ici : page de tarifs non exploitable depuis l'agent) :

| Modèle | Gamme | vCPU / RAM (à confirmer) | Hypothèse |
|---|---|---|---|
| d2-8 | Discovery | 4 vCPU partagés / 8 Go | moins cher, gigue possible (ressources partagées) |
| b2-7 | General Purpose | 2 vCPU / 7 Go | ressources garanties, fréquence standard |
| c2-7 | Compute Optimized | 2 vCPU / 7 Go | fréquence élevée, adapté au mono-thread |

Prix HT et TTC, et usage des crédits : **décision en attente** (voir rapport de mission).

## Protocole de décision

Sur chaque candidat, instance horaire supprimée après mesure :

1. Image Ubuntu 26.04 LTS (ADR-0004), puis `ansible-playbook playbooks/site.yml` avec `stable.enabled: false`.
2. `tick-bench.sh /opt/ostravon/dev/current/server/ostravon-server.x86_64 600` trois fois, dont une pendant un `stress-ng --cpu 1` concurrent qui simule le second canal.
3. `network-bench.sh <ip> 7000 <binaire>` depuis chez Erwan et chez Scott (RTT P50/P95/P99, perte).
4. Retenir l'instance **la moins chère** dont le pire P99 sur les trois passes reste ≤ 16,67 ms et le pire P95 ≤ 12 ms, avec une perte réseau < 1 %.

## Décision provisoire

**b2-7**, à confirmer par le protocole : ressources garanties (pas de voisin bruyant comme sur Discovery) pour un coût mesuré. Repli sur **c2-7** si la gigue P99 dépasse le budget, et sur **d2-8** seulement si les mesures montrent une gigue acceptable.

## Conséquences

- Le choix est réversible : resize OVH ou réinstallation complète (`docs/runbooks/full-restore.md`). L'infrastructure est entièrement décrite par Ansible.
- Les résultats des mesures doivent être ajoutés à cet ADR, qui passera alors au statut « accepté ».
