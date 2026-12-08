#!/usr/bin/env bash
# Runs the real ostravon-deploy.sh / ostravon-rollback.sh against a fake GitHub
# (file:// release list), fake cosign (checks the signer identity the bundle
# names against the regexp the deploy script requires), fake systemctl, and a
# fake server binary whose --probe answers like the game. No root, no network.
# Usage: infrastructure/tests/deploy_test.sh
set -euo pipefail

repository="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
deploy="$repository/infrastructure/deployment/ostravon-deploy.sh"
rollback="$repository/infrastructure/deployment/ostravon-rollback.sh"
manifest_writer="$repository/.github/scripts/write_manifest.py"
readonly REPO="Rwanbt/Ostravon"
readonly SIGNER="https://github.com/$REPO/.github/workflows/release-publish.yml"
readonly VERSION="0.6.4.2"

root="$(mktemp -d -t ostravon-deploy-test-XXXXXX)"
trap 'rm -rf "$root"' EXIT
checks=0
failures=0
release_count=0

expect() {
	local label="$1"; shift
	checks=$((checks + 1))
	if "$@"; then echo "PASS: $label"; else echo "FAIL: $label"; failures=$((failures + 1)); fi
}

setup_fakes() {
	mkdir -p "$root/etc" "$root/bin" "$root/gh" "$root/api/repos/$REPO"
	echo '[]' > "$root/api/repos/$REPO/releases"
	for channel in dev stable; do
		local port=7000; [[ $channel == stable ]] && port=7001
		printf 'OSTRAVON_CHANNEL=%s\nOSTRAVON_PORT=%s\nOSTRAVON_REPOSITORY=%s\n' "$channel" "$port" "$REPO" \
			> "$root/etc/$channel.env"
	done
	cat > "$root/bin/cosign" <<'EOF'
#!/usr/bin/env bash
bundle="" regexp="" issuer="" trusted=""
while [[ $# -gt 1 ]]; do
	case "$1" in
		--bundle) bundle="$2"; shift 2 ;;
		--trusted-root) trusted="$2"; shift 2 ;;
		--certificate-identity-regexp) regexp="$2"; shift 2 ;;
		--certificate-oidc-issuer) issuer="$2"; shift 2 ;;
		*) shift ;;
	esac
done
if [[ "${FAKE_TUF_UNAVAILABLE:-0}" == 1 ]]; then
	if [[ -z "$trusted" ]]; then echo "tuf refresh failed: HTTP 403" >&2; exit 1; fi
	[[ -s "$trusted" ]] || exit 1
fi
[[ "$issuer" == "https://token.actions.githubusercontent.com" ]] || exit 1
[[ "$(cat "$bundle")" =~ $regexp ]]
EOF
	printf '#!/usr/bin/env bash\necho "$*" >> "%s/systemctl.log"\n' "$root" > "$root/bin/systemctl"
	chmod +x "$root/bin/"*
	echo 0 > "$root/players"
}

# make_release <tag> <channel> <ref> <build> [prerelease=true|false] [signer ref] [mode=ok|broken|corrupt]
make_release() {
	local tag="$1" channel="$2" ref="$3" build="$4" prerelease="${5:-true}" signer_ref="${6:-$3}" mode="${7:-ok}"
	local folder="$root/gh/$tag" stage; stage="$(mktemp -d)"
	release_count=$((release_count + 1))
	mkdir -p "$folder" "$stage/server"
	cat > "$stage/server/ostravon-server.x86_64" <<EOF
#!/usr/bin/env bash
[[ "$mode" != broken ]] || exit 1
echo "PROBE OK server=$VERSION channel=$channel players=\$(cat "$root/players") client=$VERSION target=x"
EOF
	chmod +x "$stage/server/ostravon-server.x86_64"
	local archive="ostravon-server-$VERSION+$tag-linux-x86_64.tar.gz"
	tar -C "$stage" -czf "$folder/$archive" server
	python3 "$manifest_writer" "$folder" --channel "$channel" --release-id "$tag" --version "$VERSION" \
		--commit "$tag" --ref "$ref" --author test --created-at "2026-01-01T00:00:${release_count}Z" \
		--build-number "$build" --workflow test
	[[ "$mode" != corrupt ]] || echo "tampered" >> "$folder/$archive"
	echo "$SIGNER@$signer_ref" > "$folder/manifest.json.sigstore.json"
	local list="$root/api/repos/$REPO/releases"
	jq --arg tag "$tag" --argjson pre "$prerelease" --arg folder "$folder" --arg archive "$archive" \
		--arg created "2026-01-01T00:00:$(printf '%02d' "$release_count")Z" \
		'[{tag_name: $tag, draft: false, prerelease: $pre, created_at: $created,
		   assets: ([$archive, "manifest.json", "manifest.json.sigstore.json"]
		     | map({name: ., browser_download_url: ("file://" + $folder + "/" + .)}))}] + .' \
		"$list" > "$list.new"
	mv "$list.new" "$list"
	rm -rf "$stage"
}

remove_release() {
	local list="$root/api/repos/$REPO/releases"
	jq --arg tag "$1" 'map(select(.tag_name != $tag))' "$list" > "$list.new" && mv "$list.new" "$list"
}

run_deploy() {
	env OSTRAVON_CONFIG_ROOT="$root/etc" OSTRAVON_INSTALL_ROOT="$root/opt" OSTRAVON_STATE_ROOT="$root/var" \
		OSTRAVON_API="file://$root/api" OSTRAVON_COSIGN="$root/bin/cosign" OSTRAVON_SYSTEMCTL="$root/bin/systemctl" \
		OSTRAVON_HISTORY_DIR="$root" OSTRAVON_PROBE_ATTEMPTS=2 OSTRAVON_PROBE_INTERVAL_SECONDS=0 "${extra_env[@]}" "$@" > "$root/last.log" 2>&1
	local status=$?
	sed 's/^/    | /' "$root/last.log"
	return $status
}

current() { basename "$(readlink "$root/opt/$1/current" 2>/dev/null)" 2>/dev/null || true; }
previous() { basename "$(readlink "$root/opt/$1/previous" 2>/dev/null)" 2>/dev/null || true; }
logged() { grep -q "$1" "$root/last.log"; }
is() { [[ "$1" == "$2" ]]; }
fails() { ! "$@"; }

extra_env=()
setup_fakes

echo "== dry run installs nothing"
make_release dev-aaaaaaa1 dev refs/heads/dev 1
expect "dry run succeeds" run_deploy "$deploy" dev --dry-run
expect "dry run reports the plan" logged "dry run: would install dev-aaaaaaa1"
expect "dry run leaves no current link" is "$(current dev)" ""

echo "== dev installs the dev pre-release, idempotently"
expect "deploy dev" run_deploy "$deploy" dev
expect "current is dev-aaaaaaa1" is "$(current dev)" dev-aaaaaaa1
expect "provenance logged" logged "provenance verified"
expect "second run is a no-op" run_deploy "$deploy" dev
expect "no-op says already current" logged "already current"

echo "== channels never cross"
make_release v0.6.4.2-bbbbbbb1 stable refs/heads/main 1 false
expect "dev ignores a stable release" run_deploy "$deploy" dev
expect "dev stays on dev-aaaaaaa1" is "$(current dev)" dev-aaaaaaa1
make_release dev-ccccccc1 stable refs/heads/main 2 true refs/heads/main
expect "dev refuses a pre-release built from main" fails run_deploy "$deploy" dev
expect "refusal names the signature" logged "does not come from release-publish.yml on the dev ref"
remove_release dev-ccccccc1
make_release dev-ddddddd1 dev refs/heads/dev 2 true refs/heads/dev_erwan
expect "dev refuses a manifest claiming dev but signed on dev_erwan" fails run_deploy "$deploy" dev
remove_release dev-ddddddd1
expect "stable installs the main release" run_deploy "$deploy" stable
expect "stable current is v0.6.4.2-bbbbbbb1" is "$(current stable)" v0.6.4.2-bbbbbbb1
make_release v0.6.4.2-eeeeeee1 dev refs/heads/dev 2 false refs/heads/dev
expect "stable refuses a release signed on dev" fails run_deploy "$deploy" stable
expect "stable stays on v0.6.4.2-bbbbbbb1" is "$(current stable)" v0.6.4.2-bbbbbbb1
remove_release v0.6.4.2-eeeeeee1

echo "== corrupted artifact is refused before any switch"
make_release dev-fffffff1 dev refs/heads/dev 2 true refs/heads/dev corrupt
expect "corrupted download fails" fails run_deploy "$deploy" dev
expect "SHA-256 mismatch reported" logged "SHA-256 mismatch"
expect "dev still on dev-aaaaaaa1" is "$(current dev)" dev-aaaaaaa1
remove_release dev-fffffff1

echo "== unhealthy release rolls back automatically and is never retried"
make_release dev-0000002a dev refs/heads/dev 2
expect "deploy build 2" run_deploy "$deploy" dev
make_release dev-0000003b dev refs/heads/dev 3 true refs/heads/dev broken
expect "broken release fails the deploy" fails run_deploy "$deploy" dev
expect "automatic rollback logged" logged "automatic rollback: current -> dev-0000002a"
expect "current back on dev-0000002a" is "$(current dev)" dev-0000002a
expect "next timer run skips the blocked release" run_deploy "$deploy" dev
expect "still dev-0000002a" is "$(current dev)" dev-0000002a

echo "== stale releases are never installed"
make_release dev-0000001c dev refs/heads/dev 1
expect "older build is skipped" run_deploy "$deploy" dev
expect "stale skip logged" logged "is not newer than the installed build 2"
remove_release dev-0000001c

echo "== players connected defer the restart"
echo 2 > "$root/players"
make_release dev-0000004d dev refs/heads/dev 4
expect "deploy deferred" run_deploy "$deploy" dev
expect "deferral logged" logged "deferring dev-0000004d: 2 player(s) connected"
expect "still dev-0000002a while players play" is "$(current dev)" dev-0000002a
extra_env=(OSTRAVON_MAX_DEFER_MINUTES=0)
expect "deferral limit reached deploys" run_deploy "$deploy" dev
expect "current is dev-0000004d" is "$(current dev)" dev-0000004d
expect "previous is dev-0000002a" is "$(previous dev)" dev-0000002a
extra_env=()
echo 0 > "$root/players"

echo "== manual rollback"
start=$SECONDS
ln -s "$rollback" "$root/bin/ostravon-rollback"
expect "rollback succeeds through a PATH symlink" run_deploy "$root/bin/ostravon-rollback" dev
expect "rollback under a minute" is "$(( SECONDS - start < 60 ))" 1
expect "current is dev-0000002a" is "$(current dev)" dev-0000002a
expect "rolled-back release is not reinstalled" run_deploy "$deploy" dev
expect "still dev-0000002a after timer" is "$(current dev)" dev-0000002a
expect "unblock" run_deploy "$deploy" dev --unblock dev-0000004d
expect "deploy after unblock" run_deploy "$deploy" dev
expect "current is dev-0000004d again" is "$(current dev)" dev-0000004d
expect "systemctl targeted the channel unit" grep -q "restart ostravon@dev.service" "$root/systemctl.log"
expect "stable unit restarted once" is "$(grep -c 'ostravon@stable' "$root/systemctl.log")" 1

expect "history records deploys and rollbacks" grep -q "manual rollback dev-0000004d -> dev-0000002a" "$root/dev-deploy.log"

echo "== bounded authenticated trust-root fallback"
make_release dev-0000005e dev refs/heads/dev 5
echo '{}' > "$root/trusted-root.json"
extra_env=(FAKE_TUF_UNAVAILABLE=1)
expect "TUF unavailable without fallback fails closed" fails run_deploy "$deploy" dev --dry-run
extra_env=(FAKE_TUF_UNAVAILABLE=1 OSTRAVON_TRUSTED_ROOT="$root/trusted-root.json" OSTRAVON_TRUSTED_ROOT_EXPIRES=2000-01-01T00:00:00Z)
expect "expired fallback fails closed" fails run_deploy "$deploy" dev --dry-run
expect "expiry error reported" logged "trust root expired"
extra_env=(FAKE_TUF_UNAVAILABLE=1 OSTRAVON_TRUSTED_ROOT="$root/trusted-root.json" OSTRAVON_TRUSTED_ROOT_EXPIRES=invalid)
expect "invalid expiry fails closed" fails run_deploy "$deploy" dev --dry-run
extra_env=(FAKE_TUF_UNAVAILABLE=1 OSTRAVON_TRUSTED_ROOT="$root/trusted-root.json" OSTRAVON_TRUSTED_ROOT_EXPIRES=2099-01-01T00:00:00Z)
expect "valid fallback verifies signature and archive" run_deploy "$deploy" dev --dry-run
expect "fallback usage reported" logged "administrator-provisioned trust root"
expect "dry run leaves current unchanged" is "$(current dev)" dev-0000004d
make_release dev-0000006f dev refs/heads/dev 6 true refs/heads/dev_erwan
expect "fallback still rejects wrong signer" fails run_deploy "$deploy" dev --dry-run
expect "fallback still refuses a different channel" fails run_deploy "$deploy" stable --release dev-0000006f --dry-run
extra_env=()
remove_release dev-0000006f
remove_release dev-0000005e

echo "== first deployment failure never becomes an installed current release"
rm -f "$root/opt/dev/current" "$root/opt/dev/previous"
make_release dev-0000007a dev refs/heads/dev 7 true refs/heads/dev broken
expect "first boot failure is reported" fails run_deploy "$deploy" dev
expect "no current link after first boot failure" is "$(current dev)" ""
expect "failed initial release blocked" grep -qxF dev-0000007a "$root/var/dev/deploy/blocked-releases"
expect "failed initial service stopped" grep -q "stop ostravon@dev.service" "$root/systemctl.log"
make_release dev-0000008b dev refs/heads/dev 8
expect "next healthy release can bootstrap" run_deploy "$deploy" dev
expect "healthy release now current" is "$(current dev)" dev-0000008b

echo "Deploy tests: $((checks - failures)) passed, $failures failed."
[[ $failures -eq 0 ]]
