# Benchmarks

| Script | Mesure | Où l'exécuter |
|---|---|---|
| `tick-bench.sh <binaire serveur> [s] [port]` | temps de calcul par tick (P95/P99 de la pire fenêtre de 10 s) avec 2 clients headless ; code 1 si le budget est dépassé | sur l'instance (ADR-0003) |
| `network-bench.sh <hôte> <port> <binaire>` | RTT ICMP P50/P95/P99, perte de paquets, temps de réponse de `--probe` (UDP/ENet) | depuis le poste de chaque joueur |

Budgets : tick P95 ≤ 12 ms, P99 ≤ 16,67 ms (une période de 60 Hz). Le temps de `--probe` inclut le démarrage de Godot (≈ 0,7 s en local) : comparez-le entre sites, pas à la latence réseau.

Référence locale (poste de dev, pas OVH), 2026-12-07 :

```text
Machine: 16 vCPU, AMD Ryzen 7 2700 Eight-Core Processor
clients in game: 2
windows=3 worst_p95_ms=0.868 worst_p99_ms=1.019 max_ms=1.496
```
