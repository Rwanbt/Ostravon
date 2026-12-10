#!/usr/bin/env bash
# Runs the GDScript invariant, parity and dynamic-layout suites headless in a throwaway project.
# Usage: tools/acoustics/reflection_budget_check.sh /path/to/godot
# Exits 0 only when every suite reports PASS and no script error reached the log.
set -uo pipefail

godot="${1:?Usage: $0 /path/to/godot}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# load.gd preloads the layouts at res:// root, so the nexus copies keep their import paths.
cp "$here/reflection_budget.gd" "$here/reflection_budget_test.gd" "$here/reflection_budget.py" "$work/"
cp "$here/nexus/load_scenarios.gd" "$here/nexus/load_scenarios_parity.gd" "$work/"
printf 'config_version=5\n\n[application]\nconfig/name="reflection-budget-invariants"\n' > "$work/project.godot"
# WHY an import pass: class_name registration lives in .godot/global_script_class_cache.cfg.
XDG_DATA_HOME="$work/home" "$godot" --headless --import --path "$work" >"$work/import.log" 2>&1
status=0
if ! python3 "$work/reflection_budget.py" layouts --ticks=1000 > "$work/_reflection_layout_frames.json"; then
	echo "FAIL runner export: python3 unavailable or the reference refused the layout export"
	exit 1
fi
run_suite() {
	local log="$work/$1.log"
	XDG_DATA_HOME="$work/home" "$godot" --headless --audio-driver Dummy --path "$work" --script "$2" >"$log" 2>&1
	local suite_status=$?
	cat "$log"
	# WHY the verdict line and not the word anywhere: a port may print "PASS" from any message,
	# so each suite must exit 0, stay clean of FAIL/SCRIPT ERROR, and still print its verdict.
	if [[ $suite_status -ne 0 ]] || grep -qE 'SCRIPT ERROR|^ERROR:' "$log" || grep -q '^FAIL' "$log" \
		|| ! grep -q 'PASS' "$log"; then
		echo "FAIL runner $1: exit $suite_status"
		status=1
	fi
}
run_suite reflection_budget_test reflection_budget_test.gd
run_suite reflection_budget_parity load_scenarios_parity.gd
if [[ $status -eq 0 ]]; then echo "ok reflection_budget_test load_scenarios_parity"; fi
exit $status
