#!/usr/bin/env bash
# Idempotent WireGuard peer management for the Ostravon server.
#
# In "existing" mode the Ansible role cannot rewrite wg0.conf (it does not hold
# the server private key) and must not: a rewrite would drop every peer that is
# not declared, because WireGuard identifies peers by public key. This script
# edits only peer additions/removals, keeps a backup, and applies a single peer
# with `wg set`, which neither rewrites the interface nor interrupts tunnels.
#
# A peer written in wg0.conf is only a declaration. The running interface is
# the truth for handshakes: after a manual restart, a partial restore or any
# drift, a declared peer can be absent from wg0. `add` therefore reconciles the
# active interface instead of trusting the file alone, and `check --live`
# reports the real enrolment.
#
# Usage:
#   ostravon-peer.sh add    <name> <public-key> <10.77.0.N/32> [--psk-file F]
#   ostravon-peer.sh remove <name>
#   ostravon-peer.sh list
#   ostravon-peer.sh check  <name> <public-key> <address> [--live]
# Options: --dry-run, --conf PATH (default /etc/wireguard/wg0.conf), --live
# Env: WG_APPLY=0 skips every `wg` call (tests and dry runs).
set -euo pipefail

readonly NAME_PATTERN='^[a-z][a-z0-9-]{1,31}$'
readonly KEY_PATTERN='^[A-Za-z0-9+/]{43}=$'
readonly ADDRESS_PATTERN='^10\.77\.0\.([0-9]{1,3})/32$'

die() { printf 'ostravon-peer: %s\n' "$*" >&2; exit 1; }
info() { printf 'ostravon-peer: %s\n' "$*"; }
usage() { sed -n '/^# Usage:/,/^# Env:/p' "$0" | sed 's/^# \{0,1\}//'; }

conf="${WG_CONF:-/etc/wireguard/wg0.conf}"
apply="${WG_APPLY:-1}"
dry_run=0
live=0
psk_file=""

action=""
positionals=()
while (($#)); do
	case "$1" in
		add | remove | list | check)
			[[ -n "$action" ]] || action="$1"
			shift
			;;
		--dry-run) dry_run=1; shift ;;
		--conf) conf="${2:?--conf needs a path}"; shift 2 ;;
		--psk-file) psk_file="${2:?--psk-file needs a path}"; shift 2 ;;
		--apply) apply=1; shift ;;
		--live) live=1; shift ;;
		--) shift; positionals+=("$@"); break ;;
		-*) die "unknown option $1" ;;
		*) positionals+=("$1"); shift ;;
	esac
done

if [[ -z "$action" ]]; then
	usage >&2
	exit 2
fi

name="${positionals[0]:-}"
public_key="${positionals[1]:-}"
address="${positionals[2]:-}"
if [[ "$action" != "list" && -z "$name" ]]; then
	die "peer name required"
fi
if [[ "$action" == "add" || "$action" == "check" ]]; then
	[[ -n "$public_key" ]] || die "peer public key required"
	[[ -n "$address" ]] || die "peer address required"
fi

[[ -r "$conf" ]] || die "cannot read $conf"
if [[ "$dry_run" == 0 && "$apply" == 1 && "$(id -u)" != 0 ]]; then
	die "root is required unless --dry-run"
fi

valid_name() { [[ "$1" =~ $NAME_PATTERN ]]; }
valid_key() { [[ "$1" =~ $KEY_PATTERN ]]; }
valid_address() {
	[[ "$1" =~ $ADDRESS_PATTERN ]] || return 1
	local last="${BASH_REMATCH[1]}"
	((10#$last >= 2 && 10#$last <= 254))
}

# Prints every value of "<field> = ..." in the file. Matching uses exact string
# comparison afterwards because a WireGuard key is base64 and may contain "+"
# or "/", which grep would read as a regular expression.
config_value() {
	awk -v field="$1" '
		$0 ~ "^[[:space:]]*" field "[[:space:]]*=" {
			value = $0
			sub(/^[^=]*=[[:space:]]*/, "", value)
			sub(/[[:space:]]+$/, "", value)
			print value
		}
	' "$conf"
}

key_present() { config_value PublicKey | grep -qxF -- "$1"; }
address_present() { config_value AllowedIPs | grep -qxF -- "$1"; }
name_present() { grep -qE "^#[[:space:]]*${1}[[:space:]]*$" "$conf"; }

# The starting line of a peer block: its "# name" comment when this script
# wrote it, otherwise the [Peer] line. Removal by name therefore only applies
# to peers this script created, which is the only case where a name exists.
peer_start_line() {
	local line
	line="$(grep -nE "^#[[:space:]]*${1}[[:space:]]*$" "$conf" | head -1 | cut -d: -f1)" || true
	if [[ -z "$line" ]]; then
		line="$(grep -nE "^[[:space:]]*\[Peer\]" "$conf" | head -1 | cut -d: -f1)" || true
		# A nameless [Peer] is only assumed to be this peer when it is the only one.
		[[ "$(grep -cE '^[[:space:]]*\[Peer\]' "$conf")" == 1 ]] || line=""
	fi
	printf '%s' "$line"
}

interface_name() { basename "$conf" .conf; }

# `wg show` is the only proof that the interface carries a peer; the file is
# not. An empty or unreadable answer is an absence, never a silent success.
active_peer_present() {
	wg show "$(interface_name)" peers 2>/dev/null | grep -qxF -- "$public_key"
}

active_allowed_ips() {
	wg show "$(interface_name)" allowed-ips 2>/dev/null \
		| awk -v peer="$public_key" '$1 == peer { $1 = ""; sub(/^[[:space:]]+/, ""); print; exit }'
}

peer_preshared_key() {
	awk -v peer="$public_key" '
		/^[[:space:]]*\[Peer\]/ { in_peer = 1; matches = 0; next }
		/^[[:space:]]*\[/ { in_peer = 0; next }
		in_peer && /^[[:space:]]*PublicKey[[:space:]]*=/ {
			value = $0
			sub(/^[^=]*=[[:space:]]*/, "", value)
			sub(/[[:space:]]+$/, "", value)
			matches = (value == peer)
			next
		}
		in_peer && matches && /^[[:space:]]*PresharedKey[[:space:]]*=/ {
			value = $0
			sub(/^[^=]*=[[:space:]]*/, "", value)
			sub(/[[:space:]]+$/, "", value)
			print value
			exit
		}
	' "$conf"
}

# `wg set` is deliberately narrower than `wg syncconf`: it updates one peer and
# cannot drop a live peer that the file does not declare.
wg_set_peer() {
	local iface="$1" psk psk_path=""
	local -a args=(set "$iface" peer "$public_key" allowed-ips "$address")
	psk="$(peer_preshared_key)"
	if [[ -n "$psk" ]]; then
		psk_path="$(mktemp)"
		chmod 600 "$psk_path"
		printf '%s\n' "$psk" > "$psk_path"
		args+=(preshared-key "$psk_path")
	fi
	if ! wg "${args[@]}"; then
		rm -f "$psk_path"
		die "wg set failed for $name on $iface"
	fi
	rm -f "$psk_path"
}

sync_active_peer() {
	local iface current
	iface="$(interface_name)"
	if [[ "$dry_run" == 1 ]]; then
		info "dry run: would ensure $name is active on $iface"
		return 0
	fi
	if [[ "$apply" != 1 ]]; then
		info "WG_APPLY=0: $name is declared but $iface was not synchronised"
		return 0
	fi
	command -v wg >/dev/null || die "wg is not installed"
	if active_peer_present; then
		current="$(active_allowed_ips)"
		if [[ "$current" == "$address" ]]; then
			info "$name already declared and active on $iface: nothing to do"
			return 0
		fi
		wg_set_peer "$iface"
		info "synchronised $name on $iface with wg set"
		return 0
	fi
	wg_set_peer "$iface"
	info "added $name to the active interface $iface with wg set"
}

# `wg syncconf` is kept for removal: it drops the peer from the running
# interface and does not interrupt the remaining tunnels.
apply_config() {
	if [[ "$apply" != 1 ]]; then
		info "WG_APPLY=0: configuration written but not applied"
		return 0
	fi
	command -v wg >/dev/null || die "wg is not installed"
	command -v wg-quick >/dev/null || die "wg-quick is not installed"
	local iface stripped
	iface="$(interface_name)"
	stripped="$(mktemp)"
	wg-quick strip "$iface" > "$stripped"
	wg syncconf "$iface" "$stripped"
	rm -f "$stripped"
	info "applied with wg syncconf (existing tunnels untouched)"
}

backup() {
	local dir path
	dir="$(dirname "$conf")/backups"
	mkdir -p "$dir"
	chmod 700 "$dir"
	path="$dir/$(basename "$conf").$(date -u +%Y%m%dT%H%M%SZ)"
	cp -a "$conf" "$path"
	chmod 600 "$path"
	info "backup written to $path"
}

add_peer() {
	valid_name "$name" || die "invalid name '$name'"
	valid_key "$public_key" || die "invalid WireGuard public key"
	valid_address "$address" || die "invalid address '$address' (10.77.0.2-254/32)"

	if key_present "$public_key"; then
		# The file already declares this key, which says nothing about the
		# running interface: reconcile wg0 instead of returning "nothing to do".
		sync_active_peer
		return 0
	fi
	name_present "$name" && die "name '$name' exists with another key; remove it first"
	address_present "$address" && die "address $address is already assigned"

	# Built with explicit newlines: "$(printf ...)" strips trailing ones and
	# would concatenate the keys onto a single line.
	local entry
	entry=$'\n# '"$name"$'\n[Peer]\nPublicKey = '"$public_key"$'\n'
	if [[ -n "$psk_file" ]]; then
		[[ -r "$psk_file" ]] || die "cannot read $psk_file"
		entry+="PresharedKey = $(tr -d '[:space:]' < "$psk_file")"$'\n'
	fi
	entry+="AllowedIPs = $address"$'\n'

	if [[ "$dry_run" == 1 ]]; then
		info "dry run: would add $name ($address)"
		return 0
	fi
	backup
	printf '%s' "$entry" >> "$conf"
	chmod 600 "$conf"
	info "added $name at $address"
	sync_active_peer
}

remove_peer() {
	valid_name "$name" || die "invalid name '$name'"
	local start end total
	start="$(peer_start_line "$name")"
	[[ -n "$start" ]] || { info "peer '$name' is absent: nothing to do"; return 0; }
	[[ "$dry_run" == 1 ]] && { info "dry run: would remove $name (line $start)"; return 0; }

	total="$(wc -l < "$conf")"
	# The block starts at its comment (or its [Peer]) and ends before the next
	# named peer or interface section. Scanning must consume this block's own
	# [Peer] line first, otherwise only the comment line would be deleted.
	end="$start"
	seen_peer=0
	while ((end <= total)); do
		local line
		line="$(sed -n "${end}p" "$conf")"
		if [[ "$line" =~ ^#[[:space:]]*[a-z][a-z0-9-]*[[:space:]]*$ ]]; then
			((seen_peer == 1)) && break
		elif [[ "$line" =~ ^[[:space:]]*\[Peer\] ]]; then
			((seen_peer == 1)) && break
			seen_peer=1
		elif [[ "$line" =~ ^[[:space:]]*\[ ]]; then
			((seen_peer == 1)) && break
		fi
		((end++))
	done

	backup
	sed -i "${start},$((end - 1))d" "$conf"
	chmod 600 "$conf"
	[[ -s "$conf" ]] || die "refusing an empty configuration"
	info "removed $name"
	apply_config
}

check_peer() {
	valid_key "$public_key" || die "invalid public key"
	if ! { name_present "$name" && key_present "$public_key" && address_present "$address"; }; then
		exit 1
	fi
	if [[ "$live" == 1 ]]; then
		command -v wg >/dev/null || die "wg is not installed"
		active_peer_present || exit 1
		[[ "$(active_allowed_ips)" == "$address" ]] || exit 1
	fi
	exit 0
}

case "$action" in
	add) add_peer ;;
	remove) remove_peer ;;
	list)
		grep -nE "^#|^[[:space:]]*(PublicKey|AllowedIPs|PresharedKey)" "$conf" \
			| sed -E 's/(PresharedKey[[:space:]]*=[[:space:]]*).*/\1<redacted>/'
		;;
	check) check_peer ;;
esac
