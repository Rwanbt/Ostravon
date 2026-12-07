#!/usr/bin/env bash
# Server tick budget benchmark: starts the exported server with two headless
# clients for a duration, collects TICK_STATS lines and checks the worst window
# against P95 <= 12 ms and P99 <= 16.67 ms. Run it on the candidate instance.
# Usage: tick-bench.sh <server binary> [seconds=120] [port=17990]
set -euo pipefail
export LC_ALL=C

binary="${1:?Usage: $0 <server binary> [seconds] [port]}"
seconds="${2:-120}"
port="${3:-17990}"
work="$(mktemp -d)"
pids=()
cleanup() { for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done; }
trap cleanup EXIT

"$binary" --headless -- --server --port="$port" --channel=bench > "$work/server.log" 2>&1 &
pids+=($!)
sleep 3
for name in BenchA BenchB; do
	"$binary" --headless -- --join=127.0.0.1 --port="$port" --name="$name" > "$work/$name.log" 2>&1 &
	pids+=($!)
done
sleep "$seconds"
cleanup
pids=()

echo "Machine: $(nproc) vCPU, $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | xargs)"
for name in BenchA BenchB; do
	grep -q 'En jeu' "$work/$name.log" || { echo "$name never joined the match" >&2; exit 1; }
done
echo "clients in game: 2"
{ grep "^TICK_STATS" "$work/server.log" || [[ $? -eq 1 ]]; } | tail -n +2 > "$work/windows.log"
if [[ ! -s "$work/windows.log" ]]; then
	echo "No TICK_STATS window after warm-up; run longer than 20 s." >&2
	exit 1
fi
awk '{ for (i = 1; i <= NF; i++) { split($i, kv, "="); v[kv[1]] = kv[2] }
	if (v["p95_ms"] > p95) p95 = v["p95_ms"]; if (v["p99_ms"] > p99) p99 = v["p99_ms"]
	if (v["max_ms"] > mx) mx = v["max_ms"]; n++ }
	END { printf "windows=%d worst_p95_ms=%.3f worst_p99_ms=%.3f max_ms=%.3f\n", n, p95, p99, mx
		exit (p95 <= 12.0 && p99 <= 16.67) ? 0 : 1 }' "$work/windows.log"
