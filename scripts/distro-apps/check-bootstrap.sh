#!/bin/bash
# Usage: check-bootstrap.sh <bootstrap zip> <app package name>
# Fails if the bootstrap still refers to the com.termux app data directory,
# misses a program that the app needs, or contains build-only packages.
set -euo pipefail

ZIP="${1:?Usage: $0 <bootstrap zip> <app package name>}"
PACKAGE_NAME="${2:?Usage: $0 <bootstrap zip> <app package name>}"
OLD_PATH="/data/data/com.termux/"
OLD_PATH_REGEX="/data/data/com[.]termux/"
NEW_PREFIX="/data/data/$PACKAGE_NAME/files/usr"

# Comment lines (but not shebangs), and a hint that proot prints.
HARMLESS='^[[:blank:]]*(#([^!]|$)|\*|//)|^It seems that termux-exec is active and is prepending'

REQUIRED="bin/bash bin/login bin/proot libexec/proot/loader bin/nano bin/ssh
bin/sshd bin/pulseaudio bin/xz bin/tar bin/pkill bin/ifconfig bin/am
share/X11/xkb SYMLINKS.txt"
UNWANTED="python doxygen tcl swig gdbm libxslt docbook-xsl texinfo"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
zip_mb="$(du -m "$ZIP" | cut -f1)"
unzip -q "$ZIP" -d "$work"
cd "$work"
bad=0

while IFS= read -r file; do
	lines="$(LC_ALL=C grep -aoE "[[:print:][:blank:]]*${OLD_PATH_REGEX}[[:print:]]*" "$file" | LC_ALL=C grep -vE "$HARMLESS" || true)"
	if [ -n "$lines" ]; then
		echo "OLD PATH  $file: $(head -n 1 <<< "$lines" | cut -c 1-160)"
		bad=1
	fi
done < <(grep -rlaF -- "$OLD_PATH" . || true)

if ! grep -qaF -- "$NEW_PREFIX" bin/bash; then
	echo "bin/bash does not use $NEW_PREFIX"
	bad=1
fi

for file in $REQUIRED; do
	# Symlinks are only listed in SYMLINKS.txt, as "target←./path".
	if [ ! -e "$file" ] && ! grep -q "←\./$file\$" SYMLINKS.txt; then
		echo "MISSING   $file"
		bad=1
	fi
done

second_stage="etc/termux/termux-bootstrap/second-stage/termux-bootstrap-second-stage.sh"
if ! grep -qx 'export TERMUX_PACKAGE_MANAGER="apt"' "$second_stage"; then
	echo "$second_stage would not run the postinst scripts"
	bad=1
fi

for package in $UNWANTED; do
	if grep -qx "Package: $package" var/lib/dpkg/status; then
		echo "UNWANTED  $package"
		bad=1
	fi
done

echo "$(grep -c '^Package: ' var/lib/dpkg/status) packages, $(du -sm . | cut -f1) MB unpacked, $zip_mb MB zipped."
[ "$bad" -eq 0 ] && echo "OK: no references to $OLD_PATH"
exit "$bad"
