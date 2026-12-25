#!/bin/bash
# Usage: check-debs.sh <dir with .deb files>
# Fails if any built package still refers to the com.termux app data
# directory, or if nothing was installed under the termux.debian12 prefix.
set -euo pipefail

DEBS_DIR="${1:?Usage: $0 <debs dir>}"
OLD_PATH="/data/data/com.termux/"
OLD_PATH_REGEX="/data/data/com[.]termux/"
NEW_PREFIX="data/data/termux.debian12/files/usr"

# Comment lines (but not shebangs), and a hint that proot prints.
HARMLESS='^[[:blank:]]*(#([^!]|$)|\*|//)|^It seems that termux-exec is active and is prepending'

shopt -s nullglob
debs=("$DEBS_DIR"/*.deb)
if [ ${#debs[@]} -eq 0 ]; then
	echo "No .deb files found in '$DEBS_DIR'"
	exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
bad=0

for deb in "${debs[@]}"; do
	name="$(basename "$deb")"
	rm -rf "$work/pkg"
	mkdir -p "$work/pkg"
	dpkg-deb -R "$deb" "$work/pkg"

	# Files installed in the wrong place.
	if [ -e "$work/pkg/data/data/com.termux" ]; then
		echo "WRONG PREFIX  $name"
		bad=1
	fi

	# Text and binary files, and symlinks, that mention the old path.
	hits="$(cd "$work/pkg" && {
		while IFS= read -r file; do
			lines="$(LC_ALL=C grep -aoE "[[:print:][:blank:]]*${OLD_PATH_REGEX}[[:print:]]*" "$file" | LC_ALL=C grep -vE "$HARMLESS" || true)"
			if [ -n "$lines" ]; then
				printf '%s: %s\n' "$file" "$(head -n 1 <<< "$lines" | cut -c 1-160)"
			fi
		done < <(grep -rlaF -- "$OLD_PATH" . || true)
		find . -type l -lname "*$OLD_PATH*"
	})"
	if [ -n "$hits" ]; then
		echo "OLD PATH      $name"
		sed 's|^|                |' <<< "$hits"
		bad=1
	fi

	[ -d "$work/pkg/$NEW_PREFIX" ] && touch "$work/new_prefix_seen"
done

if [ ! -e "$work/new_prefix_seen" ]; then
	echo "No package installs files under /$NEW_PREFIX"
	bad=1
fi

echo "Checked ${#debs[@]} packages."
[ "$bad" -eq 0 ] && echo "OK: no references to $OLD_PATH"
exit "$bad"
