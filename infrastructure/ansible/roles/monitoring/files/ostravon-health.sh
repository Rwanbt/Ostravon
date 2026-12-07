#!/usr/bin/env bash
# One health sample per run: JSON on stdout, one line appended to the log.
# Exits 1 when a critical threshold is crossed so `systemctl --failed` and the
# journal report it; the sample is still written. No daemon, no exporter, no
# network listener: the data stays on the machine and is read over SSH.
set -uo pipefail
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
failed_units="$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | paste -sd, -)"
deployed="$(readlink -f /opt/ostravon/dev/current 2>/dev/null | awk -F/ '{print $NF}')"
handshake_age=-1
if command -v wg >/dev/null 2>&1; then
	newest="$(wg show wg0 latest-handshakes 2>/dev/null | awk '{print $2}' | sort -n | tail -1)"
	if [[ -n "${newest:-}" && "$newest" != 0 ]]; then
		handshake_age=$(( $(date +%s) - newest ))
	fi
fi

sample="$(printf '{"ts":"%s","load1":%s,"steal_pct":%s,"mem_available_mb":%s,"swap_used_mb":%s,"disk_pct":%s,"wg_handshake_age_s":%s,"failed_units":"%s","deployed_dev":"%s"}' \
	"$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$load1" "$steal_pct" "$mem_available_mb" "$swap_used_mb" \
	"$disk_pct" "$handshake_age" "$failed_units" "${deployed:-none}")"
printf '%s\n' "$sample" | tee -a "$LOG_DIR/health.log" "$STATE_DIR/latest.json" > /dev/null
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
