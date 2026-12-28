#!/bin/sh
# Pack the complete source of the kernel that build.sh built, which is this
# repository together with everything from OPPO that it downloaded. The archive
# is attached to each release, and build.sh runs in it without downloading the
# sources again.
#
# Usage:
#   ./source-archive.sh <work-directory> <archive.tar.xz>

set -eu

NAME="ultra-kernel-reno5f"
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
WORK=$(CDPATH= cd -- "$1" && pwd)
ARCHIVE=$2

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
mkdir "$STAGE/$NAME"
( cd "$HERE" && git ls-files -z --cached --others --exclude-standard |
	tar -c --null -T - ) | tar -x -C "$STAGE/$NAME"

tar -c --sort=name --owner=0 --group=0 -C "$STAGE" "$NAME" > "$STAGE/source.tar"
# Rename the files only, and leave the targets of the links as they are.
tar -r --sort=name --owner=0 --group=0 --exclude=.git \
	--transform="s,^src,$NAME/work/src,S" -f "$STAGE/source.tar" -C "$WORK" src
xz -T0 -c "$STAGE/source.tar" > "$ARCHIVE"
