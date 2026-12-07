#!/usr/bin/env bash
# Tests the peer administration script against a temporary configuration.
# Never touches /etc/wireguard, never applies anything (WG_APPLY=0), and never
# uses a real device key: the keys below are throwaway test values.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../scripts/ostravon-peer.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
conf="$work/wg0.conf"

export WG_APPLY=0
export WG_CONF="$conf"

# Valid 32-byte base64 keys, generated for this test only.
key_a="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
key_b="BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB="
key_c="CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC="

failures=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; failures=$((failures + 1)); }
expect_ok() { if "$@" >/dev/null 2>&1; then pass "$*"; else fail "$*"; fi; }
expect_rc() {
	local expected="$1"
	shift
	local rc=0
	"$@" >/dev/null 2>&1 || rc=$?
	[[ "$rc" == "$expected" ]] && pass "rc=$expected: $*" || fail "rc=$rc (expected $expected): $*"
}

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
expect_ok "$script" add scott "$key_b" 10.77.0.10/32 --dry-run
[[ "$(sha256sum "$conf" | cut -d' ' -f1)" == "$seed_sum" ]] && pass "dry run left the file untouched" || fail "dry run wrote to the file"

echo "== add is idempotent"
expect_ok "$script" add scott "$key_b" 10.77.0.10/32
grep -q "^# scott$" "$conf" && pass "peer block added" || fail "peer block missing"
first_sum="$(sha256sum "$conf" | cut -d' ' -f1)"
expect_ok "$script" add scott "$key_b" 10.77.0.10/32
[[ "$(sha256sum "$conf" | cut -d' ' -f1)" == "$first_sum" ]] && pass "second add is a no-op" || fail "second add rewrote the file"

echo "== the interface section is preserved verbatim"
[[ "$(sed -n '/^\[Interface\]/,/^$/p' "$conf")" == "$seed_interface" ]] && pass "interface untouched" || fail "interface changed"

echo "== check reports presence and absence"
expect_rc 0 "$script" check scott "$key_b" 10.77.0.10/32
expect_rc 1 "$script" check scott "$key_c" 10.77.0.10/32
expect_rc 1 "$script" check absent "$key_b" 10.77.0.10/32

echo "== duplicate address and duplicate name are refused"
expect_rc 1 "$script" add other "$key_c" 10.77.0.10/32
expect_rc 1 "$script" add scott "$key_c" 10.77.0.11/32
expect_rc 1 "$script" add bad "$key_c" 10.77.0.1/32
expect_rc 1 "$script" add bad "not-a-key" 10.77.0.12/32

echo "== remove drops only the target and keeps the interface"
expect_ok "$script" remove scott
grep -q "^# scott$" "$conf" && fail "peer block still present" || pass "peer block removed"
grep -q "^PublicKey = $key_b$" "$conf" && fail "removed peer key still present" || pass "removed peer key is gone"
[[ "$(grep -cE '^\[Peer\]' "$conf")" == 1 ]] && pass "exactly the other peer remains" || fail "unexpected peer count"
grep -q "^PublicKey = $key_a$" "$conf" && pass "other peer preserved" || fail "other peer lost"
[[ "$(sed -n '/^\[Interface\]/,/^$/p' "$conf")" == "$seed_interface" ]] && pass "interface still untouched" || fail "interface changed on removal"
expect_ok "$script" remove scott

echo "== a hidden preshared key is never printed by list"
printf 'PSKSECRETSECRETSECRETSECRETSECRETSECRETSECR=\n' > "$work/psk"
"$script" add scott "$key_b" 10.77.0.10/32 --psk-file "$work/psk" >/dev/null
if "$script" list | grep -q 'PSKSECRET'; then fail "list leaked the preshared key"; else pass "list redacts the preshared key"; fi
grep -q '^PresharedKey = PSKSECRET' "$conf" && pass "preshared key stored when provided" || fail "preshared key not stored"

echo
if ((failures > 0)); then
	echo "Peer tests: $failures failure(s)." >&2
	exit 1
fi
echo "Peer tests: all passed."
