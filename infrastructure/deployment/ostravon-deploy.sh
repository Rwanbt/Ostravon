#!/usr/bin/env bash
# Pull deployment of one channel from GitHub Releases (ADR-0001).
# Usage: ostravon-deploy.sh <dev|stable> [--dry-run] [--release <id>] [--unblock <id>]
#   dev    installs only signed pre-releases built from refs/heads/dev
#   stable installs only signed releases built from refs/heads/main or a v* tag
# Steps: lock -> select -> verify signature (provenance) -> verify manifest
# (channel, ref, newer build) -> download -> SHA-256 -> defer if players ->
# extract -> previous/current -> restart -> probe -> automatic rollback.
# Idempotent: an installed, older, or blocked release is never (re)installed.
set -euo pipefail

# readlink -f: the scripts are invoked through /usr/local/sbin symlinks.
script_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck source-path=SCRIPTDIR source=ostravon-common.sh
source "${OSTRAVON_LIB:-$script_dir/ostravon-common.sh}"

readonly RELEASE_ID_PATTERN='^(dev-[0-9a-f]{7,40}|v[0-9]+(\.[0-9]+){1,3}(-[0-9a-f]{7,40})?)$'
readonly SERVER_ASSET_PATTERN='^ostravon-server-[0-9A-Za-z.+_-]+-linux-x86_64\.tar\.gz$'
readonly RELEASES_KEPT=5
readonly OIDC_ISSUER="https://token.actions.githubusercontent.com"
readonly DEFAULT_MAX_DEFER_MINUTES=30

usage() { echo "Usage: $0 <dev|stable> [--dry-run] [--release <id>] [--unblock <id>]" >&2; exit 2; }

parse_arguments() {
	[[ $# -ge 1 ]] || usage
	channel="$1"; shift
	require_channel "$channel"
	dry_run=0; requested=""; unblock=""
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--dry-run) dry_run=1; shift ;;
			--release) requested="${2:?}"; shift 2 ;;
			--unblock) unblock="${2:?}"; shift 2 ;;
			*) usage ;;
		esac
	done
}

api_get() {
	local url="$1" output="$2"
	local headers=(-H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: 2022-11-28")
	[[ -n "${OSTRAVON_GITHUB_TOKEN:-}" ]] && headers+=(-H "Authorization: Bearer $OSTRAVON_GITHUB_TOKEN")
	# The ETag keeps the 60-second timer inside GitHub's anonymous rate limit:
	# a 304 answer does not count and reuses the cached list.
	curl --fail --silent --show-error --location --max-time 30 "${headers[@]}" \
		--etag-compare "$state_root/releases.etag" --etag-save "$state_root/releases.etag" \
		-o "$output.download" -w '%{http_code}' "$url" > "$output.status"
	if [[ "$(cat "$output.status")" == 304 ]]; then
		[[ -s "$output" ]] || fail "GitHub answered 304 but no cached release list exists"
	else
		mv "$output.download" "$output"
	fi
	rm -f "$output.download" "$output.status"
}

download() {
	curl --fail --silent --show-error --location --max-time 600 -o "$2" "$1"
}

# Prints the tag of the newest candidate release for the channel, skipping
# blocked releases. dev: pre-releases dev-*; stable: full releases v*.
select_release() {
	local list="$state_root/releases.json"
	local api="${OSTRAVON_API:-https://api.github.com}"
	api_get "$api/repos/${OSTRAVON_REPOSITORY:?}/releases?per_page=50" "$list"
	local filter='.[] | select(.draft | not)'
	if [[ "$channel" == dev ]]; then
		filter+=' | select(.prerelease and (.tag_name | startswith("dev-")))'
	else
		filter+=' | select((.prerelease | not) and (.tag_name | startswith("v")))'
	fi
	local tag
	while read -r tag; do
		if [[ -n "$requested" && "$tag" != "$requested" ]]; then continue; fi
		if [[ -z "$requested" ]] && is_blocked "$tag"; then continue; fi
		echo "$tag"
		return 0
	done < <(jq -r "[$filter] | sort_by(.created_at) | reverse | .[].tag_name" "$list")
	return 1
}

asset_url() {
	jq -er --arg tag "$1" --arg name "$2" \
		'.[] | select(.tag_name == $tag) | .assets[] | select(.name == $name) | .browser_download_url' \
		"$state_root/releases.json"
}

# Provenance: the manifest must be signed by release-publish.yml running on the
# channel's own ref. A dev build therefore cannot pass as stable, nor a build
# from a personal branch as either.
verify_signature() {
	local manifest="$1" bundle="$2" ref_pattern
	if [[ "$channel" == dev ]]; then ref_pattern='refs/heads/dev'; else ref_pattern='refs/(heads/main|tags/v[0-9.]+)'; fi
	local repository="${OSTRAVON_REPOSITORY//./\\.}"
	local identity="^https://github\\.com/$repository/\\.github/workflows/release-publish\\.yml@${ref_pattern}\$"
	# Keep the normal online TUF verification as the first choice. If fetching
	# trusted metadata fails, a separately authenticated, time-bounded trust
	# root can be provisioned by the administrator. Never skip signature checks.
	local cosign="${OSTRAVON_COSIGN:-cosign}" output expiry now
	local -a verification=(verify-blob --bundle "$bundle"
		--certificate-identity-regexp "$identity" --certificate-oidc-issuer "$OIDC_ISSUER")
	if ! output="$("$cosign" "${verification[@]}" "$manifest" 2>&1)"; then
		printf '%s\n' "$output" >&2
		if [[ "$output" == *"tuf refresh failed"* && -n "${OSTRAVON_TRUSTED_ROOT:-}" && -n "${OSTRAVON_TRUSTED_ROOT_EXPIRES:-}" ]]; then
			[[ -r "$OSTRAVON_TRUSTED_ROOT" ]] || fail "configured Sigstore trust root is unreadable"
			expiry="$(date -u -d "$OSTRAVON_TRUSTED_ROOT_EXPIRES" +%s)" || fail "invalid Sigstore trust root expiration"
			now="$(date -u +%s)"
			(( now < expiry )) || fail "configured Sigstore trust root expired; refresh authenticated TUF metadata"
			log "online TUF refresh unavailable; verifying with the administrator-provisioned trust root (expires $OSTRAVON_TRUSTED_ROOT_EXPIRES)"
			if ! output="$("$cosign" "${verification[@]}" --trusted-root "$OSTRAVON_TRUSTED_ROOT" "$manifest" 2>&1)"; then
				printf '%s\n' "$output" >&2
				fail "signature of $tag does not come from release-publish.yml on the $channel ref"
			fi
		else
			fail "signature of $tag does not come from release-publish.yml on the $channel ref"
		fi
	fi
	log "provenance verified: release-publish.yml on $ref_pattern"
}

verify_manifest() {
	local manifest="$1" current_build="$2"
	[[ "$(manifest_field "$manifest" schema)" == 1 ]] || fail "unsupported manifest schema"
	[[ "$(manifest_field "$manifest" channel)" == "$channel" ]] || fail "$tag is not a $channel release"
	[[ "$(manifest_field "$manifest" release_id)" == "$tag" ]] || fail "manifest release_id differs from tag $tag"
	local ref; ref="$(manifest_field "$manifest" ref)"
	case "$channel:$ref" in
		dev:refs/heads/dev | stable:refs/heads/main | stable:refs/tags/v*) ;;
		*) fail "$tag was built from $ref, which may not feed channel $channel" ;;
	esac
	build_number="$(manifest_field "$manifest" build_number)"
	version="$(manifest_field "$manifest" version)"
	if [[ -z "$requested" && "$build_number" -le "$current_build" ]]; then
		log "$tag (build $build_number) is not newer than the installed build $current_build: nothing to do"
		exit 0
	fi
	server_asset="$(jq -er '[.assets[] | select(.name | startswith("ostravon-server-"))] | if length == 1 then .[0].name else error("one server asset expected") end' "$manifest")"
	[[ "$server_asset" =~ $SERVER_ASSET_PATTERN ]] || fail "unexpected server asset name $server_asset"
	server_sha256="$(jq -er --arg name "$server_asset" '.assets[] | select(.name == $name) | .sha256' "$manifest")"
}

verify_archive() {
	local archive="$1"
	echo "$server_sha256  $archive" | sha256sum -c --quiet - || fail "SHA-256 mismatch for $server_asset: corrupted or tampered download"
	if tar -tzf "$archive" | grep -vqE '^server(/[^/]+)?/?$'; then
		fail "$server_asset contains entries outside server/"
	fi
	log "SHA-256 verified for $server_asset"
}

current_build_number() {
	local current; current="$(link_target current)"
	if [[ -n "$current" && -f "$releases_dir/$current/manifest.json" ]]; then
		manifest_field "$releases_dir/$current/manifest.json" build_number
	else
		echo 0
	fi
}

# Restart policy with players connected (docs/runbooks/deploy.md): defer while
# the running server reports players, at most OSTRAVON_MAX_DEFER_MINUTES, then
# restart anyway. Gameplay is untouched; the probe reports the player count.
should_defer() {
	local current; current="$(link_target current)"
	local deferred_since="$state_root/deferred-$tag"
	[[ -n "$current" ]] || return 1
	local line; line="$(probe_server "$current" "$(manifest_field "$releases_dir/$current/manifest.json" version)")" || return 1
	local players="${line##*players=}"; players="${players%% *}"
	[[ "$players" =~ ^[0-9]+$ && "$players" -gt 0 ]] || { rm -f "$deferred_since"; return 1; }
	[[ -f "$deferred_since" ]] || date +%s > "$deferred_since"
	local waited=$(( ($(date +%s) - $(cat "$deferred_since")) / 60 ))
	local limit="${OSTRAVON_MAX_DEFER_MINUTES:-$DEFAULT_MAX_DEFER_MINUTES}"
	if [[ "$waited" -lt "$limit" ]]; then
		log "deferring $tag: $players player(s) connected (waited ${waited}/${limit} min)"
		return 0
	fi
	log "deferral limit reached with $players player(s): restarting anyway"
	return 1
}

install_release() {
	local work="$1"
	local target="$releases_dir/$tag"
	rm -rf "$target.partial"
	mkdir -p "$target.partial"
	tar -xzf "$work/$server_asset" -C "$target.partial" --no-same-owner --no-same-permissions
	cp "$work/manifest.json" "$work/manifest.json.sigstore.json" "$target.partial/"
	chmod -R a+rX,go-w "$target.partial"
	rm -rf "$target"
	mv -T "$target.partial" "$target"
}

switch_to() {
	local new="$1" old; old="$(link_target current)"
	[[ -n "$old" && "$old" != "$new" ]] && point_link previous "$old"
	point_link current "$new"
	log "current -> $new${old:+, previous -> $old}"
}

rollback_after_failure() {
	local failed="$1" previous="$2"
	block_release "$failed"
	if [[ -z "$previous" ]]; then
		# No healthy release to roll back to: stop the failed instance and
		# clear its current link so the next eligible release can bootstrap.
		"$systemctl_command" stop "$service" || log "warning: could not stop failed service"
		if [[ "$(link_target current)" == "$failed" ]]; then
			rm -f "$install_root/current"
		fi
		fail "$failed is unhealthy and no previous release exists"
	fi
	point_link current "$previous"
	log "automatic rollback: current -> $previous"
	if ! restart_server || ! wait_until_healthy "$previous" "$(manifest_field "$releases_dir/$previous/manifest.json" version)"; then
		fail "rollback to $previous is unhealthy too: manual action required (docs/runbooks/diagnostic.md)"
	fi
	fail "$failed failed its health probe; rolled back to $previous"
}

prune_releases() {
	local keep=("$(link_target current)" "$(link_target previous)") release
	while read -r release; do
		[[ " ${keep[*]} " == *" $release "* ]] && continue
		rm -rf "${releases_dir:?}/$release"
		log "pruned $release"
	done < <(find "$releases_dir" -mindepth 1 -maxdepth 1 -type d -printf '%T@ %f\n' \
		| sort -rn | cut -d' ' -f2- | tail -n +$((RELEASES_KEPT + 1)))
}

deploy() {
	if ! tag="$(select_release)"; then
		log "no ${requested:-eligible} $channel release found"
		[[ -z "$requested" ]] || exit 1
		exit 0
	fi
	[[ "$tag" =~ $RELEASE_ID_PATTERN ]] || fail "unexpected release id '$tag'"
	if [[ "$tag" == "$(link_target current)" ]]; then
		log "$tag already current: nothing to do"
		return 0
	fi
	work="$(mktemp -d "$state_root/download-XXXXXX")"
	trap 'rm -rf "$work"' EXIT
	download "$(asset_url "$tag" manifest.json)" "$work/manifest.json"
	download "$(asset_url "$tag" manifest.json.sigstore.json)" "$work/manifest.json.sigstore.json"
	verify_signature "$work/manifest.json" "$work/manifest.json.sigstore.json"
	verify_manifest "$work/manifest.json" "$(current_build_number)"
	download "$(asset_url "$tag" "$server_asset")" "$work/$server_asset"
	verify_archive "$work/$server_asset"
	if [[ $dry_run -eq 1 ]]; then
		log "dry run: would install $tag (version $version, build $build_number) and restart $service"
		return 0
	fi
	if should_defer; then return 0; fi
	local previous; previous="$(link_target current)"
	install_release "$work"
	switch_to "$tag"
	if ! restart_server || ! wait_until_healthy "$tag" "$version"; then
		rollback_after_failure "$tag" "$previous"
	fi
	rm -f "$state_root/deferred-$tag"
	prune_releases
	log "deployed $tag (version $version, build $build_number)"
	record_history "deployed $tag version=$version build=$build_number previous=${previous:-none}"
}

main() {
	parse_arguments "$@"
	init_layout
	exec 9> "$state_root/deploy.lock"
	flock -n 9 || { log "another deploy or rollback holds the lock: skipping"; exit 0; }
	if [[ -n "$unblock" ]]; then
		grep -vxF "$unblock" "$blocked_file" > "$blocked_file.new" || [[ $? -eq 1 ]]
		mv "$blocked_file.new" "$blocked_file"
		log "release $unblock unblocked"
		return 0
	fi
	deploy
}

main "$@"
