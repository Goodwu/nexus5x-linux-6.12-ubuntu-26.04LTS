#!/bin/bash
# Build the Nexus 5X baseline kernel (and for QEMU "virt": same Image).
set -euo pipefail
TOP=$(cd "$(dirname "$0")/.." && pwd)
KSRC=$TOP/src/linux-6.12.112-bullhead
KOUT=$TOP/out/kernel
MODOUT=$TOP/out/modules
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
# Keep generated release strings, timestamps and embedded build metadata stable
# across clean rebuilds of the deterministic prepare-kernel tree.
export SOURCE_DATE_EPOCH=1767225600
export KBUILD_BUILD_TIMESTAMP="Thu Jan  1 00:00:00 UTC 2026"
export KBUILD_BUILD_USER=bullhead KBUILD_BUILD_HOST=build
export KBUILD_BUILD_VERSION=1
MAKE="make -C $KSRC O=$KOUT -j$(nproc)"

# kernel.org 6.12.112 + patches/0001-0058 (+ local patches/diag/*.patch if present), regenerated each build.
"$TOP/scripts/prepare-kernel.sh"

# The bullhead board DTS are already in the tree: prepare-kernel.sh copies
# them in and commits them before applying patches/*.patch (patches 0034 and
# 0036 modify bullhead-usb.dtsi, so they must not be re-copied afterwards).

# The baseline configuration is a full .config (not defconfig + fragment): the
# device-tested trim configuration plus Bluetooth LE, UHID, the ASIX USB NIC
# chain, the three charging read-only drivers and a minimal nftables set. See
# config/README.md. scripts/kernel.config stays for the upstream RAM-boot
# BusyBox build only.
mkdir -p "$KOUT"
# Kbuild otherwise increments this file on repeated builds in the same O= tree.
rm -f "$KOUT/.version"
cp "$TOP/config/baseline.config" "$KOUT/.config"
$MAKE olddefconfig
if ! cmp -s "$KOUT/.config" "$TOP/config/baseline.config"; then
	echo "ERROR: olddefconfig changed config/baseline.config; refusing to build" >&2
	diff -u "$TOP/config/baseline.config" "$KOUT/.config" >&2 || true
	exit 1
fi

# Upstream msm Makefile race: msm_gem_submit.o (in msm-y) includes
# adreno/adreno_gpu.h but only adreno-y objects depend on the generated
# register headers. Under -j it can be compiled before GENHDR runs and fail
# with "adreno_common.xml.h: No such file or directory". Generate the headers
# first with the exact command cmd_headergen uses (--no-validate), so the race
# cannot happen. No source change is involved.
REGS=$KSRC/drivers/gpu/drm/msm/registers
GEN=$KOUT/drivers/gpu/drm/msm/generated
mkdir -p "$GEN"
for x in adreno/a2xx adreno/a3xx adreno/a4xx adreno/a5xx adreno/a6xx \
	adreno/a6xx_gmu adreno/adreno_common adreno/adreno_pm4 \
	display/dsi_phy_7nm display/dsi_phy_10nm display/dsi_phy_14nm \
	display/dsi_phy_20nm display/dsi_phy_28nm_8960 display/dsi_phy_28nm \
	display/dsi display/hdmi display/mdp4 display/mdp5 display/mdp_common \
	display/sfpb; do
	python3 "$REGS/gen_header.py" --no-validate --rnn "$REGS" \
		--xml "$REGS/$x.xml" c-defines > "$GEN/$(basename $x).xml.h"
done

$MAKE Image.gz
$MAKE modules
for rev in rev-101 rev-10; do
	$MAKE qcom/msm8992-lg-bullhead-$rev-learn.dtb
done
KVER=$(cat "$KOUT/include/config/kernel.release")
# The charging indicator is part of this fork's baseline contract.  Keep the
# two runtime modules together with the exact Image/DTB build that generated
# them; do not silently fall back to a module from an older release.
INDICATOR_LPG="$KOUT/drivers/leds/rgb/leds-qcom-lpg.ko"
INDICATOR_STATUS="$KOUT/drivers/power/supply/pmi8994_charger_status.ko"
test -s "$INDICATOR_LPG" || { echo "ERROR: missing $INDICATOR_LPG" >&2; exit 1; }
test -s "$INDICATOR_STATUS" || { echo "ERROR: missing $INDICATOR_STATUS" >&2; exit 1; }
# Full module set for the baseline root filesystem (/lib/modules/<release>).
# CONFIG_MODVERSIONS is off, so the module tree must come from this exact build.
rm -rf "$MODOUT"
make -C "$KSRC" O="$KOUT" INSTALL_MOD_PATH="$MODOUT" INSTALL_MOD_STRIP=1 \
	modules_install
depmod -b "$MODOUT" "$KVER"
echo "modules installed: $(find "$MODOUT" -name '*.ko' | wc -l) under $MODOUT/lib/modules/$KVER"
IMAGE_SHA=$(sha256sum "$KOUT/arch/arm64/boot/Image.gz" | awk '{print $1}')
CONFIG_SHA=$(sha256sum "$KOUT/.config" | awk '{print $1}')
SOURCE_COMMIT=$(git -C "$KSRC" rev-parse HEAD)
{
	echo "source_commit=$SOURCE_COMMIT"
	echo "config_sha256=$CONFIG_SHA"
	echo "release=$KVER"
	echo "image_gz_sha256=$IMAGE_SHA"
	for rev in rev-101 rev-10; do
		dtb="$KOUT/arch/arm64/boot/dts/qcom/msm8992-lg-bullhead-$rev-learn.dtb"
		echo "${rev}_dtb_sha256=$(sha256sum "$dtb" | awk '{print $1}')"
	done
	echo "leds_qcom_lpg_sha256=$(sha256sum "$INDICATOR_LPG" | awk '{print $1}')"
	echo "pmi8994_charger_status_sha256=$(sha256sum "$INDICATOR_STATUS" | awk '{print $1}')"
	echo "modules_dep_sha256=$(sha256sum "$MODOUT/lib/modules/$KVER/modules.dep" | awk '{print $1}')"
	echo "module_count=$(find "$MODOUT/lib/modules/$KVER" -name '*.ko' | wc -l | tr -d ' ')"
} > "$KOUT/BUILD-PROVENANCE"
# LK (aboot) loads a 64-bit kernel at 0x80000 and the DTB at 0x1e00000.
# The arm64 Image header (offset 16) holds the full in-memory size incl. BSS.
size=$(od -An -t u8 -j 16 -N 8 "$KOUT/arch/arm64/boot/Image" | tr -d ' ')
printf 'kernel image_size: %d bytes (%d MiB), limit %d\n' "$size" $((size >> 20)) $((0x1e00000 - 0x80000))
[ "$size" -lt $((0x1e00000 - 0x80000)) ] || echo "WARNING: kernel overlaps LK's DTB/ramdisk area"
ls -la "$KOUT/arch/arm64/boot/Image.gz" "$KOUT"/arch/arm64/boot/dts/qcom/*learn.dtb
