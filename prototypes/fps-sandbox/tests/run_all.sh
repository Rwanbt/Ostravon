#!/usr/bin/env bash
# Runs the runner self-test, every headless suite and the multiprocess network
# probes listed in tests/scenarios.txt (shared with run_all.ps1).
# Usage: tests/run_all.sh /path/to/godot [--skip-network]
# Logs are kept in $OSTRAVON_TEST_LOG_DIR or build/test-logs/<commit>-<time>.
set -uo pipefail

godot="${1:?Usage: $0 /path/to/godot [--skip-network]}"
skip_network="${2:-}"
project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repository="$(git -C "$project" rev-parse --show-toplevel 2>/dev/null || echo "$project")"
commit="$(git -C "$project" rev-parse --short HEAD 2>/dev/null || echo unknown)"
log_dir="${OSTRAVON_TEST_LOG_DIR:-$repository/build/test-logs/$commit-$(date -u +%Y%m%dT%H%M%SZ)}"
mkdir -p "$log_dir"
readonly SUITE_TIMEOUT=300
readonly NEGATIVE_TIMEOUT=10
readonly ERROR_PATTERN='SCRIPT ERROR|^ERROR:'
readonly SUMMARY_PATTERN='[0-9]+ passed, [0-9]+ failed'
failed=()
total=0

# Each run gets its own user:// so saved preferences never leak between suites.
isolated_data_home() {
	mktemp -d "$log_dir/user-data-XXXXXX"
}

# Prints "ok <passed>" or "FAIL <reason>" for one headless script.
evaluate_suite() {
	local log="$1" limit="$2"; shift 2
	local status=0
	XDG_DATA_HOME="$(isolated_data_home)" timeout "$limit" "$godot" --headless --path "$project" "$@" \
		> "$log" 2>&1 || status=$?
	local summary
	summary="$(grep -oE "$SUMMARY_PATTERN" "$log" | tail -1)"
	if [[ $status -eq 124 ]]; then echo "FAIL timeout after ${limit}s"
	elif [[ $status -ne 0 ]]; then echo "FAIL exit $status"
	elif grep -qE "$ERROR_PATTERN" "$log"; then echo "FAIL error in log"
	elif [[ -z "$summary" ]]; then echo "FAIL no summary"
	elif [[ "${summary##*, }" != "0 failed" ]]; then echo "FAIL $summary"
	else echo "ok ${summary%% *}"
	fi
}

self_test() {
	local check verdict ok=1
	for check in deliberate_failure_check missing_summary_check hang_check; do
		verdict="$(evaluate_suite "$log_dir/negative-$check.log" "$NEGATIVE_TIMEOUT" \
			--script "res://tests/negative/$check.gd")"
		if [[ "$verdict" == ok* ]]; then
			printf 'FAIL  %-34s runner accepted a broken suite\n' "negative $check"
			ok=0
		else
			printf 'ok    %-34s rejected (%s)\n' "negative $check" "${verdict#FAIL }"
		fi
	done
	[[ $ok -eq 1 ]]
}

run_suite() {
	local name="$1" rate="$2" verdict
	verdict="$(evaluate_suite "$log_dir/$name.log" "$SUITE_TIMEOUT" \
		--fixed-fps "$rate" --script "res://tests/$name.gd")"
	if [[ "$verdict" == ok* ]]; then
		total=$((total + ${verdict#ok }))
		printf 'ok    %-34s %s passed\n' "$name" "${verdict#ok }"
	else
		failed+=("$name")
		printf 'FAIL  %-34s %s, see %s\n' "$name" "${verdict#FAIL }" "$log_dir/$name.log"
	fi
}

run_probe() {
	local name="$1" port="$2" arguments="$3" log="$log_dir/network-$1.log" passes
	# shellcheck disable=SC2086
	if XDG_DATA_HOME="$(isolated_data_home)" "$project/tests/run_arena_network_probe.sh" \
			--godot "$godot" --port "$port" $arguments > "$log" 2>&1; then
		passes="$(grep -c '^PASS' "$log")"
		total=$((total + passes))
		printf 'ok    %-34s %d passed\n' "network $name" "$passes"
	else
		failed+=("network $name")
		printf 'FAIL  %-34s see %s\n' "network $name" "$log"
	fi
}

check_scenarios_complete() {
	local suite name missing=0
	for suite in "$project"/tests/*_test.gd; do
		name="$(basename "$suite" .gd)"
		grep -q "^suite|$name|" "$project/tests/scenarios.txt" || { echo "Unlisted suite: $name"; missing=1; }
	done
	[[ $missing -eq 0 ]]
}

echo "Logs: $log_dir"
if ! self_test; then echo "Runner self-test failed, results would not be trustworthy."; exit 1; fi
if ! check_scenarios_complete; then echo "Add every *_test.gd to tests/scenarios.txt."; exit 1; fi
XDG_DATA_HOME="$(isolated_data_home)" "$godot" --headless --path "$project" --editor --import \
	> "$log_dir/import.log" 2>&1
import_status=$?
if [[ $import_status -ne 0 ]] || grep -qE "$ERROR_PATTERN" "$log_dir/import.log"; then
	echo "FAIL  import (exit $import_status), see $log_dir/import.log"
	exit 1
fi

port=17700
while IFS='|' read -r kind name arguments; do
	case "$kind" in
		suite) run_suite "$name" "$arguments" ;;
		network)
			port=$((port + 1))
			[[ "$skip_network" == "--skip-network" ]] || run_probe "$name" "$port" "$arguments" ;;
	esac
done < <(grep -vE '^(#|$)' "$project/tests/scenarios.txt")

echo "Total: $total checks · logs in $log_dir"
if [[ ${#failed[@]} -gt 0 ]]; then
	echo "Failed: ${failed[*]}"
	exit 1
fi
