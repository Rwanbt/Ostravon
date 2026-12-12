#!/usr/bin/env bash
# Extracts the exported server archive, starts it headless, and requires:
# a successful --probe, a failing --probe on a closed port, and a TICK_STATS line.
# Usage: server-smoke.sh <build folder>
set -euo pipefail

readonly SMOKE_PORT=17950
readonly CLOSED_PORT=17951
readonly WORLD_PORT=17952
readonly TICK_REPORT_WAIT_SECONDS=15
build="${1:?Usage: $0 <build folder>}"
work="$(mktemp -d)"
server_pid=""
cleanup() {
	[[ -z "$server_pid" ]] || kill "$server_pid" 2>/dev/null || true
	rm -rf "$work"
}
trap cleanup EXIT

archives=("$build"/ostravon-server-*-linux-x86_64.tar.gz)
[[ ${#archives[@]} -eq 1 && -f "${archives[0]}" ]] || { echo "Expected one server archive in $build" >&2; exit 1; }
tar -xzf "${archives[0]}" -C "$work"
server="$work/server/ostravon-server.x86_64"

OSTRAVON_PORT=$SMOKE_PORT OSTRAVON_CHANNEL=ci "$server" --headless -- --server > "$work/server.log" 2>&1 &
server_pid=$!
for _ in $(seq 50); do
	grep -q "Ostravon server" "$work/server.log" && break
	sleep 0.2
done

"$server" --headless -- --probe "127.0.0.1:$SMOKE_PORT" | tee "$work/probe.log"
grep -q "^PROBE OK .*channel=ci" "$work/probe.log"
if "$server" --headless -- --probe "127.0.0.1:$CLOSED_PORT" > "$work/closed.log" 2>&1; then
	echo "Probe reported success on a closed port." >&2
	exit 1
fi
for _ in $(seq "$TICK_REPORT_WAIT_SECONDS"); do
	grep -q "^TICK_STATS " "$work/server.log" && break
	sleep 1
done
cat "$work/server.log"
grep -q "^TICK_STATS " "$work/server.log"
if grep -qE "SCRIPT ERROR|^ERROR:" "$work/server.log"; then
	echo "Server logged errors." >&2
	exit 1
fi
kill "$server_pid"
wait "$server_pid" || true
server_pid=""

OSTRAVON_PORT=$WORLD_PORT OSTRAVON_CHANNEL=dev "$server" --headless -- --server > "$work/world.log" 2>&1 &
server_pid=$!
for _ in $(seq 50); do
	grep -q "^Active map: Open World Lab" "$work/world.log" && break
	sleep 0.2
done
cat "$work/world.log"
grep -q "^Active map: Open World Lab" "$work/world.log"
"$server" --headless -- --probe "127.0.0.1:$WORLD_PORT" | tee "$work/world-probe.log"
grep -q "^PROBE OK .*channel=dev" "$work/world-probe.log"
if grep -qE "SCRIPT ERROR|^ERROR:" "$work/world.log"; then
	echo "World Lab server logged errors."
	exit 1
fi
echo "Arena and World Lab smoke tests passed."
