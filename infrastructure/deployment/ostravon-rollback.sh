#!/usr/bin/env bash
# Manual rollback of one channel to its previous release, in under a minute.
# Usage: ostravon-rollback.sh <dev|stable>
# The release left behind is blocked so the deploy timer does not reinstall it;
# `ostravon-deploy.sh <channel> --unblock <id>` re-allows it once fixed.
set -euo pipefail

# readlink -f: the scripts are invoked through /usr/local/sbin symlinks.
script_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
# shellcheck source-path=SCRIPTDIR source=ostravon-common.sh
source "${OSTRAVON_LIB:-$script_dir/ostravon-common.sh}"

[[ $# -eq 1 ]] || { echo "Usage: $0 <dev|stable>" >&2; exit 2; }
channel="$1"
require_channel "$channel"
init_layout
exec 9> "$state_root/deploy.lock"
flock -w 30 9 || fail "a deploy holds the lock for more than 30 s; retry"

current="$(link_target current)"
previous="$(link_target previous)"
[[ -n "$previous" && "$previous" != "$current" ]] || fail "no previous release to roll back to"
[[ -d "$releases_dir/$previous" ]] || fail "previous release $previous is missing on disk"

started=$SECONDS
block_release "$current"
point_link current "$previous"
point_link previous "$current"
log "current -> $previous, previous -> $current"
restart_server
wait_until_healthy "$previous" "$(manifest_field "$releases_dir/$previous/manifest.json" version)" \
	|| fail "$previous is unhealthy after rollback (docs/runbooks/diagnostic.md)"
log "rollback to $previous done in $((SECONDS - started)) s"
record_history "manual rollback $current -> $previous"
