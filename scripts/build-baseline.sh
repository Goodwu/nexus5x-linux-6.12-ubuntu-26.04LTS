#!/bin/bash
# Single-source baseline build: kernel/modules -> initramfs -> fastboot images.
set -euo pipefail
TOP=$(cd "$(dirname "$0")/.." && pwd)
"$TOP/scripts/fetch-sources.sh"
"$TOP/scripts/build-kernel.sh"
"$TOP/scripts/build-busybox.sh"
"$TOP/scripts/build-initramfs.sh"
"$TOP/scripts/build-bootimg.sh"
echo "baseline build complete: $TOP/out/INITRAMFS-PROVENANCE"
