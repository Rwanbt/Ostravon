#!/usr/bin/env bash
# Shared by ostravon-deploy.sh and ostravon-rollback.sh: configuration, layout,
# release links, restart, health probe and the blocked-release list.
# Layout (ADR-0001):
#   /opt/ostravon/<channel>/releases/<id>/   immutable, root-owned
#   /opt/ostravon/<channel>/{current,previous} -> releases/<id>
#   /etc/ostravon/<channel>.env               OSTRAVON_* settings
#   /var/lib/ostravon/<channel>/deploy/       deploy state (root)
#   /var/lib/ostravon/<channel>/game/         server user:// data
# Every path and command can be overridden through OSTRAVON_* variables so
# infrastructure/tests/deploy_test.sh runs the real scripts without root.

readonly SERVER_BINARY="server/ostravon-server.x86_64"
readonly PROBE_ATTEMPTS="${OSTRAVON_PROBE_ATTEMPTS:-10}"
readonly PROBE_INTERVAL_SECONDS="${OSTRAVON_PROBE_INTERVAL_SECONDS:-3}"
readonly ENV_KEY_PATTERN='^OSTRAVON_[A-Z0-9_]+$'

log() { printf '%s [%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${channel:-?}" "$*"; }
fail() { log "ERROR: $*" >&2; record_history "failed: $*"; exit 1; }

# One line per outcome in /var/log/ostravon/<channel>-deploy.log (rotated by
# logrotate), for "what ran when" questions after the journal has moved on.
record_history() {
	local directory="${OSTRAVON_HISTORY_DIR:-/var/log/ostravon}"
	[[ -d "$directory" && -w "$directory" ]] || return 0
	printf '%s %s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${channel:-?}" "$*" \
		>> "$directory/${channel:-unknown}-deploy.log"
}

require_channel() {
	case "$1" in
		dev|stable) ;;
		*) fail "channel must be dev or stable, not '$1'" ;;
	esac
}

# Reads KEY=VALUE lines without executing the file; only OSTRAVON_* keys, and
# values already set in the environment win (tests, manual overrides).
load_environment_file() {
	local file="$1" key value
	[[ -r "$file" ]] || fail "missing configuration $file"
	while IFS='=' read -r key value || [[ -n "$key" ]]; do
		[[ -z "$key" || "$key" == \#* ]] && continue
		[[ "$key" =~ $ENV_KEY_PATTERN ]] || fail "unexpected key '$key' in $file"
		value="${value%\"}"; value="${value#\"}"
		[[ -n "${!key+set}" ]] || export "$key=$value"
	done < "$file"
}

# Sets the layout variables for $channel.
init_layout() {
	config_root="${OSTRAVON_CONFIG_ROOT:-/etc/ostravon}"
	load_environment_file "$config_root/$channel.env"
	[[ "${OSTRAVON_CHANNEL:-}" == "$channel" ]] || fail "OSTRAVON_CHANNEL in $channel.env must be $channel"
	install_root="${OSTRAVON_INSTALL_ROOT:-/opt/ostravon}/$channel"
	state_root="${OSTRAVON_STATE_ROOT:-/var/lib/ostravon}/$channel/deploy"
	releases_dir="$install_root/releases"
	port="${OSTRAVON_PORT:?OSTRAVON_PORT missing in $channel.env}"
	service="ostravon@$channel.service"
	systemctl_command="${OSTRAVON_SYSTEMCTL:-systemctl}"
	blocked_file="$state_root/blocked-releases"
	mkdir -p "$releases_dir" "$state_root"
	touch "$blocked_file"
}

link_target() {
	local link="$install_root/$1"
	[[ -L "$link" ]] && basename "$(readlink "$link")"
	return 0
}

# Atomic symlink replacement: a reader sees the old or the new target, never none.
point_link() {
	local name="$1" release="$2"
	ln -sfn "releases/$release" "$install_root/.$name.new"
	mv -T "$install_root/.$name.new" "$install_root/$name"
}

is_blocked() { grep -qxF "$1" "$blocked_file"; }

block_release() {
	is_blocked "$1" || echo "$1" >> "$blocked_file"
	log "release $1 blocked: the timer will not install it again (ostravon-deploy.sh $channel --unblock $1)"
}

restart_server() {
	log "restarting $service"
	"$systemctl_command" restart "$service"
}

# Runs the installed server binary in probe mode against the local server.
# Prints the PROBE line; succeeds only when it reports the expected version.
probe_server() {
	local release="$1" expected_version="$2" output
	local binary="$releases_dir/$release/$SERVER_BINARY"
	local runner=()
	[[ -n "${OSTRAVON_PROBE_USER:-}" ]] && runner=(runuser -u "$OSTRAVON_PROBE_USER" --)
	output="$(timeout 20 "${runner[@]}" env HOME="${OSTRAVON_PROBE_HOME:-/tmp}" XDG_DATA_HOME="${OSTRAVON_PROBE_HOME:-/tmp}" "$binary" --headless -- \
		--probe "127.0.0.1:$port" 2>/dev/null | grep '^PROBE ' | tail -1)" || true
	echo "${output:-PROBE FAIL no output}"
	[[ "$output" == "PROBE OK server=$expected_version channel=$channel "* ]]
}

wait_until_healthy() {
	local release="$1" version="$2" attempt line
	for ((attempt = 1; attempt <= PROBE_ATTEMPTS; attempt++)); do
		if line="$(probe_server "$release" "$version")"; then
			log "healthy: $line"
			return 0
		fi
		log "probe $attempt/$PROBE_ATTEMPTS: $line"
		sleep "$PROBE_INTERVAL_SECONDS"
	done
	return 1
}

manifest_field() { jq -er --arg field "$2" '.[$field]' "$1"; }
