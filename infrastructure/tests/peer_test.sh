#!/usr/bin/env bash
# Tests the peer administration script against a temporary configuration.
# Never touches /etc/wireguard, never applies anything (WG_APPLY=0), and never
# uses a real device key: the values below are throwaway test material.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../scripts/ostravon-peer.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
conf="$work/wg0.conf"

export WG_APPLY=0
export WG_CONF="$conf"

key_a="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
key_b="BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB="
key_c="CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC="

failures=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; failures=$((failures + 1)); }

expect_ok() {
	local description="$1"
	shift
	if "$@" >/dev/null 2>&1; then pass "$description"; else fail "$description"; fi
}
expect_status() {
	local expected="$1" description="$2"
	shift 2
	local rc=0
	"$@" >/dev/null 2>&1 || rc=$?
	if [[ "$rc" == "$expected" ]]; then
		pass "$description"
	else
		fail "$description (rc=$rc, expected $expected)"
	fi
}
block_present() { grep -qE "^# ${1}$" "$conf"; }
key_present() { grep -qE "^PublicKey = ${1}$" "$conf"; }

cat > "$conf" <<EOF
[Interface]
Address = 10.77.0.1/24
ListenPort = 51820
PrivateKey = SERVERKEY=

# erwan
[Peer]
PublicKey = $key_a
AllowedIPs = 10.77.0.2/32
EOF
chmod 600 "$conf"
seed_sum="$(sha256sum "$conf" | cut -d' ' -f1)"
seed_interface="$(sed -n '/^\[Interface\]/,/^$/p' "$conf")"

echo "== dry run changes nothing"
expect_ok "dry run exits 0" "$script" add scott "$key_b" 10.77.0.10/32 --dry-run
if [[ "$(sha256sum "$conf" | cut -d' ' -f1)" == "$seed_sum" ]]; then
	pass "dry run left the file untouched"
else
	fail "dry run wrote to the file"
fi

echo "== add is idempotent"
expect_ok "peer added" "$script" add scott "$key_b" 10.77.0.10/32
if block_present scott; then pass "peer block present"; else fail "peer block missing"; fi
first_sum="$(sha256sum "$conf" | cut -d' ' -f1)"
expect_ok "second add exits 0" "$script" add scott "$key_b" 10.77.0.10/32
if [[ "$(sha256sum "$conf" | cut -d' ' -f1)" == "$first_sum" ]]; then
	pass "second add is a no-op"
else
	fail "second add rewrote the file"
fi

echo "== the interface section is preserved verbatim"
if [[ "$(sed -n '/^\[Interface\]/,/^$/p' "$conf")" == "$seed_interface" ]]; then
	pass "interface untouched"
else
	fail "interface changed"
fi

echo "== check reports presence and absence"
expect_status 0 "check finds the enrolled peer" "$script" check scott "$key_b" 10.77.0.10/32
expect_status 1 "check rejects another key" "$script" check scott "$key_c" 10.77.0.10/32
expect_status 1 "check rejects an unknown name" "$script" check absent "$key_b" 10.77.0.10/32

echo "== duplicate address, name and invalid input are refused"
expect_status 1 "duplicate address refused" "$script" add other "$key_c" 10.77.0.10/32
expect_status 1 "duplicate name refused" "$script" add scott "$key_c" 10.77.0.11/32
expect_status 1 "server address refused" "$script" add bad "$key_c" 10.77.0.1/32
expect_status 1 "invalid key refused" "$script" add bad "not-a-key" 10.77.0.12/32

echo "== remove drops only the target and keeps the interface"
expect_ok "peer removed" "$script" remove scott
if block_present scott; then fail "peer block still present"; else pass "peer block removed"; fi
if key_present "$key_b"; then fail "removed peer key still present"; else pass "removed peer key is gone"; fi
if [[ "$(grep -cE '^\[Peer\]' "$conf")" == 1 ]]; then
	pass "exactly the other peer remains"
else
	fail "unexpected peer count"
fi
if key_present "$key_a"; then pass "other peer preserved"; else fail "other peer lost"; fi
if [[ "$(sed -n '/^\[Interface\]/,/^$/p' "$conf")" == "$seed_interface" ]]; then
	pass "interface still untouched"
else
	fail "interface changed on removal"
fi
expect_ok "removing an absent peer is a no-op" "$script" remove scott

echo "== a preshared key is stored but never printed by list"
printf 'PSKSECRETSECRETSECRETSECRETSECRETSECRETSECR=\n' > "$work/psk"
expect_ok "peer added with a preshared key" "$script" add scott "$key_b" 10.77.0.10/32 --psk-file "$work/psk"
if "$script" list | grep -q 'PSKSECRET'; then fail "list leaked the preshared key"; else pass "list redacts the preshared key"; fi
if grep -qE '^PresharedKey = PSKSECRET' "$conf"; then
	pass "preshared key stored when provided"
else
	fail "preshared key not stored"
fi

echo "== a declared peer absent from the active interface is reconciled (field bug)"
# Regression: the file can declare a peer that wg0 does not carry. The script
# used to answer "already present: nothing to do" and never touch the
# interface. A stub `wg` records the live state so the test needs no device.
cat > "$conf" <<EOF
[Interface]
Address = 10.77.0.1/24
ListenPort = 51820
PrivateKey = SERVERKEY=

# erwan
[Peer]
PublicKey = $key_a
AllowedIPs = 10.77.0.2/32

# scott
[Peer]
PublicKey = $key_b
AllowedIPs = 10.77.0.10/32
EOF
chmod 600 "$conf"

mkdir -p "$work/bin"
cat > "$work/bin/id" <<'STUB'
#!/usr/bin/env bash
# A test run must look like root to exercise the wg path without touching
# /etc/wireguard; the fake `wg` below never leaves the temporary directory.
[[ "${1:-}" == "-u" ]] && { echo 0; exit 0; }
exec /usr/bin/id "$@"
STUB
cat > "$work/bin/wg" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
state="$FAKE_WG_STATE"
log="$FAKE_WG_LOG"
case "${1:-}" in
	show)
		case "${3:-}" in
			peers) cut -d' ' -f1 "$state" ;;
			allowed-ips) awk '{ printf "%s\t%s\n", $1, $2 }' "$state" ;;
		esac
		;;
	set)
		printf '%s\n' "$*" >> "$log"
		key="$4"
		ips="$6"
		updated="$(mktemp)"
		awk -v key="$key" -v ips="$ips" '
			{ if ($1 == key) { print key, ips; seen = 1; next } print }
			END { if (!seen) print key, ips }
		' "$state" > "$updated"
		mv "$updated" "$state"
		;;
	*) : ;;
esac
STUB
chmod +x "$work/bin/id" "$work/bin/wg"

export FAKE_WG_STATE="$work/live-state"
export FAKE_WG_LOG="$work/wg.log"
printf '%s 10.77.0.2/32\n' "$key_a" > "$FAKE_WG_STATE"
: > "$FAKE_WG_LOG"
saved_path="$PATH"
export PATH="$work/bin:$PATH"
export WG_APPLY=1

expect_ok "declared-but-inactive peer is reconciled" "$script" add scott "$key_b" 10.77.0.10/32
if grep -qF "set wg0 peer $key_b allowed-ips 10.77.0.10/32" "$FAKE_WG_LOG"; then
	pass "wg set applied the missing peer"
else
	fail "wg set was not called for the missing peer"
fi
if grep -qF "$key_b 10.77.0.10/32" "$FAKE_WG_STATE"; then
	pass "the active interface now carries the peer"
else
	fail "the peer is still absent from the active interface"
fi

echo "== a reconciled peer is a no-op on the next run"
: > "$FAKE_WG_LOG"
first_sum="$(sha256sum "$conf" | cut -d' ' -f1)"
output="$("$script" add scott "$key_b" 10.77.0.10/32 2>&1)" || true
if [[ "$output" == *"nothing to do"* ]]; then pass "second add reports nothing to do"; else fail "second add did not report a no-op"; fi
if [[ -s "$FAKE_WG_LOG" ]]; then fail "second add called wg set again"; else pass "second add left the interface alone"; fi
if [[ "$(sha256sum "$conf" | cut -d' ' -f1)" == "$first_sum" ]]; then pass "second add left the file untouched"; else fail "second add rewrote the file"; fi

echo "== drifted AllowedIPs are corrected on the active interface"
printf '%s 10.77.0.2/32\n%s 10.77.0.99/32\n' "$key_a" "$key_b" > "$FAKE_WG_STATE"
: > "$FAKE_WG_LOG"
expect_ok "drifted peer is synchronised" "$script" add scott "$key_b" 10.77.0.10/32
if grep -qF "set wg0 peer $key_b allowed-ips 10.77.0.10/32" "$FAKE_WG_LOG"; then
	pass "wg set restored the declared address"
else
	fail "wg set did not restore the declared address"
fi

echo "== check --live reports the real enrolment"
printf '%s 10.77.0.2/32\n' "$key_a" > "$FAKE_WG_STATE"
expect_status 1 "check --live rejects a declared peer missing from wg0" \
	"$script" check scott "$key_b" 10.77.0.10/32 --live
printf '%s 10.77.0.2/32\n%s 10.77.0.10/32\n' "$key_a" "$key_b" > "$FAKE_WG_STATE"
expect_status 0 "check --live accepts an active peer" \
	"$script" check scott "$key_b" 10.77.0.10/32 --live

echo "== a base64 key containing + and / is matched literally"
key_d="$(printf 'D%.0s' {1..39})+++/="
expect_ok "key with regex metacharacters added" "$script" add metachar "$key_d" 10.77.0.13/32
expect_ok "second add of that key is a no-op" "$script" add metachar "$key_d" 10.77.0.13/32
if [[ "$(grep -cF "PublicKey = $key_d" "$conf")" == 1 ]]; then
	pass "the key is declared once"
else
	fail "the key was duplicated or not declared"
fi

export PATH="$saved_path"
export WG_APPLY=0

echo
if ((failures > 0)); then
	echo "Peer tests: $failures failure(s)." >&2
	exit 1
fi
echo "Peer tests: all passed."
