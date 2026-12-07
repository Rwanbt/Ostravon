#!/usr/bin/env bash
# Runs every headless suite, the frame pacing check and the multiprocess
# network probes. Usage: tests/run_all.sh /path/to/godot [--skip-network]
set -uo pipefail

godot="${1:?Usage: $0 /path/to/godot [--skip-network]}"
skip_network="${2:-}"
project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
log_dir="$(mktemp -d -t ostravon-tests-XXXXXX)"
failed=()
total=0

run_suite() {
	local name="$1"; shift
	local log="$log_dir/$name.log"
	if timeout 300 "$godot" --headless --path "$project" "$@" > "$log" 2>&1 \
			&& ! grep -qE 'SCRIPT ERROR|^ERROR:' "$log"; then
		local summary
		summary="$(grep -oE '[0-9]+ passed, [0-9]+ failed' "$log" | tail -1)"
		total=$((total + ${summary%% *}))
		printf 'ok    %-34s %s\n' "$name" "$summary"
	else
		failed+=("$name")
		printf 'FAIL  %-34s see %s\n' "$name" "$log"
	fi
}

"$godot" --headless --path "$project" --editor --import > "$log_dir/import.log" 2>&1
for suite in "$project"/tests/*_test.gd; do
	name="$(basename "$suite" .gd)"
	rate=60
	[[ "$name" == frame_pacing_test ]] && rate=144
	run_suite "$name" --fixed-fps "$rate" --script "res://tests/$name.gd"
done

if [[ "$skip_network" != "--skip-network" ]]; then
	port=17700
	for mode in "" "--host-mode" "--duel" "--arsenal" "--aim-hotfix" "--feel" \
			"--feel --rtt 100 --jitter 8 --loss 5" "--duel --rtt 100 --jitter 8 --loss 5" \
			"--parity" "--parity --rtt 100 --jitter 8 --loss 5"; do
		port=$((port + 1))
		label="network ${mode:-basic}"
		# shellcheck disable=SC2086
		if "$project/tests/run_arena_network_probe.sh" --godot "$godot" --port "$port" $mode \
				> "$log_dir/probe-$port.log" 2>&1; then
			passes="$(grep -c '^PASS' "$log_dir/probe-$port.log")"
			total=$((total + passes))
			printf 'ok    %-34s %d passed\n' "$label" "$passes"
		else
			failed+=("$label")
			printf 'FAIL  %-34s see %s\n' "$label" "$log_dir/probe-$port.log"
		fi
	done
fi

echo "Total: $total checks · logs in $log_dir"
if [[ ${#failed[@]} -gt 0 ]]; then
	echo "Failed: ${failed[*]}"
	exit 1
fi
