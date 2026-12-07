#!/usr/bin/env bash
# Network path benchmark from a player's machine to a server: ICMP RTT
# percentiles and packet loss, plus the time a --probe takes to get an answer
# over the game port (UDP/ENet, the path players use).
# Usage: network-bench.sh <host> <port> <server binary for --probe> [pings=200]
set -euo pipefail
export LC_ALL=C

host="${1:?Usage: $0 <host> <port> <server binary> [pings]}"
port="${2:?}"
binary="${3:?}"
count="${4:-200}"

ping -n -q -c "$count" -i 0.2 "$host" | tail -2
ping -n -c "$count" -i 0.2 "$host" | sed -n 's/.*time=\([0-9.]*\) ms/\1/p' | sort -n \
	| awk '{ a[NR] = $1 } END { if (NR == 0) exit 1
		printf "icmp_rtt_ms p50=%.1f p95=%.1f p99=%.1f samples=%d\n", a[int(NR*0.50)+0], a[int(NR*0.95)+0], a[int(NR*0.99)+0], NR }'
for attempt in 1 2 3 4 5; do
	start=$(date +%s%N)
	if "$binary" --headless -- --probe "$host:$port" | grep -q '^PROBE OK'; then
		echo "probe_ms attempt=$attempt $(( ($(date +%s%N) - start) / 1000000 ))"
	else
		echo "probe attempt=$attempt FAILED"
	fi
done
