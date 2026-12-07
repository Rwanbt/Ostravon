#!/usr/bin/env bash
# Idempotent WireGuard peer management for the Ostravon server.
#
# In "existing" mode the Ansible role cannot rewrite wg0.conf (it does not hold
# the server private key) and must not: a rewrite would drop every peer that is
# not declared, because WireGuard identifies peers by public key. This script
# edits only peer additions/removals, keeps a backup, and applies the result
# with `wg syncconf`, which does not interrupt established tunnels.
#
# Usage:
#   ostravon-peer.sh add    <name> <public-key> <10.77.0.N/32> [--psk-file F]
#   ostravon-peer.sh remove <name>
#   ostravon-peer.sh list
#   ostravon-peer.sh check  <name> <public-key> <address>   (exit 0 if present)
# Options: --dry-run, --conf PATH (default /etc/wireguard/wg0.conf)
# Env: WG_APPLY=0 skips `wg syncconf` (tests and dry runs).
set -euo pipefail

readonly NAME_PATTERN='^[a-z][a-z0-9-]{1,31}$'
readonly KEY_PATTERN='^[A-Za-z0-9+/]{43}=$'
readonly ADDRESS_PATTERN='^10\.77\.0\.([0-9]{1,3})/32$'

die() { printf 'ostravon-peer: %s\n' "$*" >&2; exit 1; }
info() { printf 'ostravon-peer: %s\n' "$*"; }

conf="${WG_CONF:-/etc/wireguard/wg0.conf}"
apply="${WG_APPLY:-1}"
dry_run=0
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
		--) shift; positionals+=("$@"); break ;;
		-*) die "unknown option $1" ;;
		*) positionals+=("$1"); shift ;;
	esac
done

if [[ -z "$action" ]]; then
	sed -n '10,16p' "$0" | sed 's/^# \{0,1\}//' >&2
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

key_present() { grep -qE "^[[:space:]]*PublicKey[[:space:]]*=[[:space:]]*${1}[[:space:]]*$" "$conf"; }
address_present() { grep -qE "^[[:space:]]*AllowedIPs[[:space:]]*=[[:space:]]*${1}[[:space:]]*$" "$conf"; }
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

apply_config() {
	if [[ "$apply" != 1 ]]; then
		info "WG_APPLY=0: configuration written but not applied"
		return 0
	fi
	command -v wg >/dev/null || die "wg is not installed"
	command -v wg-quick >/dev/null || die "wg-quick is not installed"
	local iface stripped
	iface="$(basename "$conf" .conf)"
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
		info "$name already present with this key: nothing to do"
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
	apply_config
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

case "$action" in
	add) add_peer ;;
	remove) remove_peer ;;
	list)
		grep -nE "^#|^[[:space:]]*(PublicKey|AllowedIPs|PresharedKey)" "$conf" \
			| sed -E 's/(PresharedKey[[:space:]]*=[[:space:]]*).*/\1<redacted>/'
		;;
	check)
		valid_key "$public_key" || die "invalid public key"
		if name_present "$name" && key_present "$public_key" && address_present "$address"; then
			exit 0
		fi
		exit 1
		;;
esac
