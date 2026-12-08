#!/usr/bin/env bash
# Exercises the real monitor with deterministic systemctl, df, free memory from
# the running host, and a temporary sample directory. No root or network.
set -euo pipefail
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
collector="$repo/infrastructure/ansible/roles/monitoring/files/ostravon-health.sh"
mkdir -p "$root/bin" "$root/state" "$root/log" "$root/releases/dev-test"
cat > "$root/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
case "${FAKE_UNITS:-}" in
	*) printf '%s' "${FAKE_UNITS:-}" ;;
esac
STUB
cat > "$root/bin/wg" <<'STUB'
#!/usr/bin/env bash
exit 1
STUB
cat > "$root/bin/df" <<'STUB'
#!/usr/bin/env bash
printf 'Use%%\n%s%%\n' "${FAKE_DISK:-10}"
STUB
chmod +x "$root/bin/"*
export PATH="$root/bin:$PATH"
export OSTRAVON_HEALTH_DIR="$root/log"
export OSTRAVON_HEALTH_STATE="$root/state"
export OSTRAVON_HEALTH_CURRENT="$root/current"
bash "$collector" >/dev/null
jq -e '.deployed_dev == "none" and .wg_handshake_age_s == -1' "$root/state/latest.json" >/dev/null
ln -s releases/dev-test "$root/current"
FAKE_UNITS=$'ostravon-health.service loaded failed failed\n' bash "$collector" >/dev/null
jq -e '.deployed_dev == "dev-test" and .failed_units == ""' "$root/state/latest.json" >/dev/null
[[ "$(wc -l < "$root/state/latest.json")" == 1 ]]
[[ "$(wc -l < "$root/log/health.log")" == 2 ]]
if FAKE_UNITS=$'ostravon-deploy@dev.service loaded failed failed\n' bash "$collector" >/dev/null; then
	echo "Expected failed deployment to raise an alert" >&2; exit 1
fi
jq -e '.failed_units == "ostravon-deploy@dev.service"' "$root/state/latest.json" >/dev/null
if FAKE_DISK=91 bash "$collector" >/dev/null; then
	echo "Expected disk threshold alert" >&2; exit 1
fi
jq -e '.disk_pct == 91' "$root/state/latest.json" >/dev/null
bash "$collector" >/dev/null
jq -e '.failed_units == "" and .disk_pct == 10' "$root/state/latest.json" >/dev/null
[[ "$(wc -l < "$root/state/latest.json")" == 1 ]]
[[ "$(wc -l < "$root/log/health.log")" == 5 ]]
echo "Health tests: snapshot, history, missing release, self-exclusion, alerts and recovery OK."
