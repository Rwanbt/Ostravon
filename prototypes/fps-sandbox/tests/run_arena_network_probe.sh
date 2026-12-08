#!/usr/bin/env bash
# Linux/macOS counterpart of run_arena_network_probe.ps1: one dedicated server
# and two clients (or one host-mode client), exit 1 on any failed process.
set -euo pipefail

usage() {
	echo "Usage: $0 --godot PATH [--port N] [--host-mode] [--duel|--arsenal|--aim-hotfix|--feel|--parity|--projectiles|--pvp-sprint] [--rtt MS] [--jitter MS] [--loss PCT]" >&2
	exit 2
}

godot=""
port=17061
host_mode=0
probe_script="res://tests/arena_network_probe.gd"
lab_rtt=0
jitter=0
loss=0
while [[ $# -gt 0 ]]; do
	case "$1" in
		--godot) godot="$2"; shift 2 ;;
		--port) port="$2"; shift 2 ;;
		--host-mode) host_mode=1; shift ;;
		--projectiles) probe_script="res://tests/arena_projectile_probe.gd"; shift ;;
		--duel) probe_script="res://tests/arena_duel_probe.gd"; shift ;;
		--arsenal) probe_script="res://tests/arena_arsenal_probe.gd"; shift ;;
		--pvp-sprint) probe_script="res://tests/arena_pvp_sprint_probe.gd"; shift ;;
		--aim-hotfix) probe_script="res://tests/arena_aim_hotfix_probe.gd"; shift ;;
		--feel) probe_script="res://tests/arena_network_feel_probe.gd"; shift ;;
		--parity) probe_script="res://tests/arena_parity_probe.gd"; shift ;;
		--rtt) lab_rtt="$2"; shift 2 ;;
		--jitter) jitter="$2"; shift 2 ;;
		--loss) loss="$2"; shift 2 ;;
		*) usage ;;
	esac
done
[[ -n "$godot" ]] || usage
if [[ $host_mode -eq 1 && "$probe_script" != "res://tests/arena_network_probe.gd" ]]; then
	echo "The duel, arsenal, aim and feel probes use a dedicated server and two clients." >&2
	exit 2
fi

project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
log_dir="$(mktemp -d -t ostravon-arena-probe-XXXXXX)"
declare -A pids=()

start_probe() {
	local role="$1"
	local args=(--headless --max-fps 120 --path "$project" --script "$probe_script" --
		"--probe=$role" "--test-port=$port" "--probe-sync=$log_dir/bravo-checked"
		"--probe-rtt=$lab_rtt" "--probe-jitter=$jitter" "--probe-loss=$loss")
	[[ $host_mode -eq 1 ]] && args+=(--host-mode)
	"$godot" "${args[@]}" > "$log_dir/$role.out" 2> "$log_dir/$role.err" &
	pids[$role]=$!
}

wait_for_server() {
	local marker="$1"
	local deadline=$((SECONDS + 6))
	while ((SECONDS < deadline)); do
		grep -qF "$marker" "$log_dir/server.out" 2>/dev/null && return 0
		kill -0 "${pids[server]}" 2>/dev/null || break
		sleep 0.05
	done
	echo "Server did not report '$marker'. Logs: $log_dir" >&2
	return 1
}

cleanup() {
	for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
}
trap cleanup EXIT

start_probe server
wait_for_server "ENet server listens"
start_probe alpha
if [[ $host_mode -eq 0 ]]; then
	wait_for_server "1 joueur(s)"
	start_probe bravo
fi

ok=1
for role in server alpha bravo; do
	[[ -n "${pids[$role]:-}" ]] || continue
	status=0
	timeout 28 tail --pid="${pids[$role]}" -f /dev/null || { echo "$role timed out. Logs: $log_dir" >&2; ok=0; continue; }
	wait "${pids[$role]}" || status=$?
	echo "=== $role (exit $status) ==="
	cat "$log_dir/$role.out"
	cat "$log_dir/$role.err"
	if [[ $status -ne 0 ]] || grep -qE 'SCRIPT ERROR|^ERROR:' "$log_dir/$role.err"; then ok=0; fi
done
echo "Logs: $log_dir"
[[ $ok -eq 1 ]]
