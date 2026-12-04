#!/usr/bin/env bash
# Copies one plugin to a KOReader device over SSH (scp), replacing the copy
# that is already there. Only the files the plugin needs are sent: hidden
# files, documentation and editor leftovers are left out.
#
#   tools/deploy.sh IP [PLUGIN]
#
# IP is the device address shown by KOReader's SSH server
# (Tools > Network > SSH server). PLUGIN is the plugin name, with or without
# ".koplugin" (e.g. "lookuppreview"); without it, a menu lists every plugin
# of this repository.
#
# Environment:
#   KO_SSH_USER     SSH user (default: root)
#   KO_SSH_PORT     SSH port (default: 2222, KOReader's default)
#   KO_PLUGINS_DIR  plugins folder on the device (default: /mnt/us/koreader/plugins, Kindle)
#
# Restart KOReader on the device afterwards to load the new files.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SSH_USER=${KO_SSH_USER:-root}
SSH_PORT=${KO_SSH_PORT:-2222}
REMOTE_DIR=${KO_PLUGINS_DIR:-/mnt/us/koreader/plugins}

usage() {
	sed -n '2,/^$/s/^# \{0,1\}//p' "$0" >&2
	exit 2
}

[ $# -ge 1 ] && [ $# -le 2 ] || usage
case "$1" in -h|--help) usage ;; esac
HOST=$1

# Plugin selection
mapfile -t PLUGINS < <(cd "$ROOT" && ls -d -- *.koplugin | sed 's/\.koplugin$//')
if [ $# -eq 2 ]; then
	NAME=${2%/}
	NAME=${NAME%.koplugin}
	[ -d "$ROOT/$NAME.koplugin" ] || { echo "Plugin not found: $NAME.koplugin" >&2; exit 1; }
else
	echo "Which plugin should be sent to $HOST?"
	PS3="Number: "
	select NAME in "${PLUGINS[@]}"; do
		[ -n "${NAME:-}" ] && break
		echo "Invalid choice." >&2
	done
	[ -n "${NAME:-}" ] || exit 1
fi
PLUGIN="$NAME.koplugin"

# Stage only the plugin's runtime files
STAGE=$(mktemp -d)
SOCKET="$STAGE/ssh.sock"
cleanup() {
	ssh -o ControlPath="$SOCKET" -O exit "$SSH_USER@$HOST" >/dev/null 2>&1 || true
	rm -rf "$STAGE"
}
trap cleanup EXIT

(
	cd "$ROOT/$PLUGIN"
	find . \
		\( -name '.*' ! -name . \) -prune -o \
		-type f \
		! -iname '*.md' ! -iname '*.txt' ! -iname 'LICENSE*' \
		! -name '*~' ! -name '*.swp' ! -name '*.orig' ! -name '*.rej' \
		-print0
) | (cd "$ROOT/$PLUGIN" && cpio -0pdm --quiet "$STAGE/$PLUGIN")

COUNT=$(find "$STAGE/$PLUGIN" -type f | wc -l)
echo "Sending $PLUGIN ($COUNT files) to $SSH_USER@$HOST:$REMOTE_DIR/"

# One shared connection, so a password is asked at most once
SSH_OPTS=(-p "$SSH_PORT" -o ControlMaster=auto -o ControlPath="$SOCKET" -o ControlPersist=60)
ssh "${SSH_OPTS[@]}" "$SSH_USER@$HOST" \
	"mkdir -p '$REMOTE_DIR' && rm -rf '$REMOTE_DIR/$PLUGIN'"
# -O: legacy scp protocol; KOReader's SSH server has no SFTP subsystem
scp -O -r -q -P "$SSH_PORT" -o ControlPath="$SOCKET" \
	"$STAGE/$PLUGIN" "$SSH_USER@$HOST:$REMOTE_DIR/"

echo "Done. Restart KOReader to load $PLUGIN."
