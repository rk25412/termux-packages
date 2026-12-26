#!/bin/bash
# Usage: select-app.sh <app>
# Changes the sources in this checkout to build packages for the app with the
# settings in <app>.conf. As committed, they are for debian12.
set -euo pipefail
cd "$(dirname "$0")/../.."

. "scripts/distro-apps/${1:?Usage: $0 <app>}.conf"

change() { # <file> <pattern> <replacement> <text that must be there afterwards>
	sed -i.bak "s/$2/$3/" "$1"
	rm "$1.bak"
	grep -qF -- "$4" "$1" || { echo "Could not change $1" >&2; exit 1; }
}

change scripts/properties.sh '^TERMUX_APP__PACKAGE_NAME=.*' \
	"TERMUX_APP__PACKAGE_NAME=\"$PACKAGE_NAME\"" "TERMUX_APP__PACKAGE_NAME=\"$PACKAGE_NAME\""

# All apps on a phone share the ports, so each app has its own default.
for file in servconf.c.patch sshd_config.5.patch sshd_config.patch; do
	change "packages/openssh/$file" '^\(+.*\)80[0-9][0-9]' "\\1$SSH_PORT" "$SSH_PORT"
done
echo "Selected $PACKAGE_NAME, SSH port $SSH_PORT"
