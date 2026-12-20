#!/bin/bash
# Single-source baseline build: kernel/modules -> initramfs -> fastboot images.
set -euo pipefail
TOP=$(cd "$(dirname "$0")/.." && pwd)
LK_BASE=""
if [ "$#" -gt 0 ]; then
	[ "$#" -eq 2 ] && [ "$1" = "--lk-base" ] || {
		echo "usage: $0 [--lk-base sealed-32MiB-lk-image]" >&2
		exit 2
	}
	LK_BASE=$2
	[ -f "$LK_BASE" ] || { echo "ERROR: LK base does not exist: $LK_BASE" >&2; exit 1; }
fi
"$TOP/scripts/fetch-sources.sh"
"$TOP/scripts/build-kernel.sh"
"$TOP/scripts/build-busybox.sh"
"$TOP/scripts/build-initramfs.sh"
"$TOP/scripts/build-bootimg.sh"
if [ -n "$LK_BASE" ]; then
	for rev in rev-10 rev-101; do
		python3 "$TOP/scripts/pack-lk32m.py" \
			--base "$LK_BASE" \
			--boot "$TOP/out/boot-$rev.img" \
			--output "$TOP/out/lk32m-$rev.img"
	done
fi
echo "baseline build complete: $TOP/out/INITRAMFS-PROVENANCE"
