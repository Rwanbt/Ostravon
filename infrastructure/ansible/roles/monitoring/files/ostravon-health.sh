#!/usr/bin/env bash
# One health sample per run: JSON on stdout, one line appended to the log.
# Exits 1 when a critical threshold is crossed so `systemctl --failed` and the
# journal report it; the sample is still written. No daemon, no exporter, no
# network listener: the data stays on the machine and is read over SSH.
set -euo pipefail
umask 027
export LC_ALL=C

readonly LOG_DIR="${OSTRAVON_HEALTH_DIR:-/var/log/ostravon}"
readonly STATE_DIR="${OSTRAVON_HEALTH_STATE:-/var/lib/ostravon/monitor}"
readonly MEM_COMMIT_THRESHOLD_MB=256
readonly DISK_THRESHOLD_PCT=90

mkdir -p "$STATE_DIR"
[[ -w "$LOG_DIR" ]] || { echo "health: $LOG_DIR is not writable" >&2; exit 1; }

read -r _ user nice system idle iowait irq softirq steal _ < /proc/stat
readonly total=$((user + nice + system + idle + iowait + irq + softirq + steal))
previous_total="$(cat "$STATE_DIR/cpu.total" 2>/dev/null || echo 0)"
previous_steal="$(cat "$STATE_DIR/cpu.steal" 2>/dev/null || echo 0)"
printf '%s\n' "$total" > "$STATE_DIR/cpu.total"
printf '%s\n' "$steal" > "$STATE_DIR/cpu.steal"

steal_pct=0
if (( previous_total > 0 && total > previous_total )); then
	steal_pct="$(awk -v d="$((steal - previous_steal))" -v t="$((total - previous_total))" \
		'BEGIN { printf "%.2f", 100 * d / t }')"
fi

read -r load1 _ < /proc/loadavg
mem_available_mb="$(awk '/^MemAvailable:/ { printf "%d", $2 / 1024 }' /proc/meminfo)"
swap_total_mb="$(awk '/^SwapTotal:/ { printf "%d", $2 / 1024 }' /proc/meminfo)"
swap_free_mb="$(awk '/^SwapFree:/ { printf "%d", $2 / 1024 }' /proc/meminfo)"
swap_used_mb=$((swap_total_mb - swap_free_mb))
disk_pct="$(df --output=pcent / | tail -1 | tr -dc '0-9')"
failed_units="$(systemctl --failed --no-legend --plain --no-pager | awk '$1 != "ostravon-health.service" {print $1}' | paste -sd, -)"
deployed=none
current="${OSTRAVON_HEALTH_CURRENT:-/opt/ostravon/dev/current}"
if [[ -L "$current" && -d "$current" ]]; then
	deployed="$(basename "$(readlink -f "$current")")"
fi
handshake_age=-1
if command -v wg >/dev/null 2>&1; then
	newest="$(wg show wg0 latest-handshakes 2>/dev/null | awk '{print $2}' | sort -n | tail -1)" || newest=""
	if [[ -n "${newest:-}" && "$newest" != 0 ]]; then
		handshake_age=$(( $(date +%s) - newest ))
	fi
fi

sample="$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
	--argjson load1 "$load1" --argjson steal_pct "$steal_pct" \
	--argjson mem_available_mb "$mem_available_mb" --argjson swap_used_mb "$swap_used_mb" \
	--argjson disk_pct "$disk_pct" --argjson wg_handshake_age_s "$handshake_age" \
	--arg failed_units "$failed_units" --arg deployed_dev "$deployed" \
	'{ts:$ts,load1:$load1,steal_pct:$steal_pct,mem_available_mb:$mem_available_mb,swap_used_mb:$swap_used_mb,disk_pct:$disk_pct,wg_handshake_age_s:$wg_handshake_age_s,failed_units:$failed_units,deployed_dev:$deployed_dev}')"
# Keep the history append-only, but publish exactly one atomic current sample.
tmp="$(mktemp "$STATE_DIR/latest.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
printf '%s\n' "$sample" > "$tmp"
printf '%s\n' "$sample" >> "$LOG_DIR/health.log"
mv -f "$tmp" "$STATE_DIR/latest.json"
printf '%s\n' "$sample"

status=0
if (( mem_available_mb < MEM_COMMIT_THRESHOLD_MB )); then
	echo "health: memory available ${mem_available_mb} MiB < ${MEM_COMMIT_THRESHOLD_MB} MiB" >&2
	status=1
fi
if (( disk_pct > DISK_THRESHOLD_PCT )); then
	echo "health: root filesystem ${disk_pct}% > ${DISK_THRESHOLD_PCT}%" >&2
	status=1
fi
[[ -z "$failed_units" ]] || { echo "health: failed units: $failed_units" >&2; status=1; }
exit "$status"
