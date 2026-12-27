#!/bin/bash
# mkramdisk.sh <test.sh> <out> [base ramdisk] [more files...]
# Adds the test and kt to a base ramdisk that has a shell, such as the one of a
# recovery image. Linux unpacks several cpio archives in a row, so the base can
# stay compressed as it is.
set -e
[ $# -ge 2 ] || { sed -n '2,5p' "$0" >&2; exit 1; }
HERE=$(cd "$(dirname "$0")" && pwd); T=$1 O=$2 B=$3; shift 2; [ $# = 0 ] || shift
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
F="-O1 -static -nostdlib -ffreestanding -fno-builtin -fno-stack-protector"
CLANG=${CLANG:-$(command -v clang || true)}
if [ -n "$CLANG" ]; then "$CLANG" --target=aarch64-linux-gnu $F -fuse-ld=lld -o "$W/kt" "$HERE/kt.c"
else aarch64-linux-gnu-gcc $F -o "$W/kt" "$HERE/kt.c"; fi
cp "$T" "$W/test.sh"; chmod 755 "$W/test.sh" "$W/kt"; [ $# = 0 ] || cp "$@" "$W/"
(cd "$W" && find . -mindepth 1 | cpio -o -H newc 2>/dev/null) | gzip > "$O.add"
cat ${B:+"$B"} "$O.add" > "$O"; rm "$O.add"; ls -l "$O"
