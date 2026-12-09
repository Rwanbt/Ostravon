#!/usr/bin/env bash
# Runs the GDScript invariant and parity suite headless in a throwaway project.
# Usage: tools/acoustics/reflection_budget_check.sh /path/to/godot
# Exits 0 only when the suite reports PASS and no script error reached the log.
set -uo pipefail

godot="${1:?Usage: $0 /path/to/godot}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp "$here/reflection_budget.gd" "$here/reflection_budget_test.gd" "$here/reflection_budget.py" "$work/"
printf 'config_version=5\n\n[application]\nconfig/name="reflection-budget-invariants"\n' > "$work/project.godot"
log="$work/run.log"
# WHY an import pass: class_name registration lives in .godot/global_script_class_cache.cfg.
XDG_DATA_HOME="$work/home" "$godot" --headless --import --path "$work" >"$work/import.log" 2>&1
XDG_DATA_HOME="$work/home" "$godot" --headless --audio-driver Dummy --path "$work" --script reflection_budget_test.gd >"$log" 2>&1
status=$?
cat "$log"
if [[ $status -ne 0 ]] || grep -qE 'SCRIPT ERROR|^ERROR:' "$log"; then echo "FAIL runner: exit $status"; exit 1; fi
if grep -q '^FAIL' "$log"; then echo "FAIL checks: $(grep -c '^FAIL' "$log")"; exit 1; fi
if ! awk '/^---json:/{getline; print; exit}' "$log" | grep -q '"failed":0'; then echo "FAIL summary"; exit 1; fi
echo "ok reflection_budget_test"
