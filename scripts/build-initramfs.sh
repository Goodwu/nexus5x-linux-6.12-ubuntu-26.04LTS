#!/bin/bash
# Pack the Debian handoff init + exact kernel modules into the cpio initramfs.
set -euo pipefail
TOP=$(cd "$(dirname "$0")/.." && pwd)
STAGE=$TOP/out/initramfs
KOUT=$TOP/out/kernel
MODROOT=$TOP/out/modules/lib/modules
KVER=$(cat "$KOUT/include/config/kernel.release")
KPROV=$KOUT/BUILD-PROVENANCE
[ -s "$KPROV" ] || { echo "ERROR: missing kernel provenance; run build-kernel.sh first" >&2; exit 1; }
[ -d "$MODROOT/$KVER" ] || { echo "ERROR: modules are not installed for kernel release $KVER" >&2; exit 1; }
[ -s "$MODROOT/$KVER/modules.dep" ] || { echo "ERROR: modules.dep is missing for kernel release $KVER" >&2; exit 1; }
CONFIG_SHA=$(sha256sum "$KOUT/.config" | awk '{print $1}')
EXPECTED_CONFIG_SHA=$(sha256sum "$TOP/config/baseline.config" | awk '{print $1}')
[ "$CONFIG_SHA" = "$EXPECTED_CONFIG_SHA" ] || { echo "ERROR: kernel config does not match config/baseline.config" >&2; exit 1; }
PROV_SOURCE=$(awk -F= '$1=="source_commit"{print $2}' "$KPROV")
PROV_RELEASE=$(awk -F= '$1=="release"{print $2}' "$KPROV")
PROV_CONFIG=$(awk -F= '$1=="config_sha256"{print $2}' "$KPROV")
PROV_IMAGE=$(awk -F= '$1=="image_gz_sha256"{print $2}' "$KPROV")
[ "$PROV_RELEASE" = "$KVER" ] && [ "$PROV_CONFIG" = "$CONFIG_SHA" ] || {
	echo "ERROR: kernel provenance does not match current output" >&2
	exit 1
}
IMAGE_SHA=$(sha256sum "$KOUT/arch/arm64/boot/Image.gz" | awk '{print $1}')
[ "$PROV_IMAGE" = "$IMAGE_SHA" ] || { echo "ERROR: Image.gz changed after build-kernel.sh" >&2; exit 1; }
FW_MANIFEST=$TOP/downloads/linux-firmware/SHA256SUMS.local
[ -s "$FW_MANIFEST" ] || { echo "ERROR: missing pinned linux-firmware manifest; run fetch-sources.sh" >&2; exit 1; }
(cd "$TOP/downloads/linux-firmware" && sha256sum -c SHA256SUMS.local)
rm -rf "$STAGE"
mkdir -p "$STAGE"/{bin,sbin,usr/bin,usr/sbin,dev,proc,sys,run,tmp,root,mnt,lib/modules/$KVER}
cp "$TOP/debian/initramfs/init" "$STAGE/init"
chmod 0755 "$STAGE/init"
cp "$TOP/out/busybox/busybox" "$STAGE/bin/busybox"
# The Debian handoff init uses these BusyBox applets before switch_root.
for applet in cat mkdir mount mdev sleep switch_root umount; do
	ln -s /bin/busybox "$STAGE/bin/$applet"
done
# reboot-to bootloader|recovery: BusyBox's reboot cannot pass a reason
aarch64-linux-gnu-gcc -static -Os -s -o "$STAGE/sbin/reboot-to" "$TOP/tools/reboot-to/reboot-to.c"
# touchtest [seconds]: paint what the touchscreen reports
aarch64-linux-gnu-gcc -static -Os -s -o "$STAGE/usr/bin/touchtest" "$TOP/tools/touchtest/touchtest.c"
# rtcstage: runs as PID 1 between switch_root and /sbin/init to trigger the
# Bullhead RTC restore from the persisted record (docs/rtc.md). Static, with the
# flags of the device-verified v7 build; init stages it into /run/rtcstage.
aarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror -o "$STAGE/bin/rtcstage" "$TOP/debian/initramfs/rtcstage.c"
# Wi-Fi: the modules from build-kernel.sh and the QCA6174 firmware. The
# board data (calibration) is the phone's own, copied at boot from its vendor
# partition (rootfs/usr/share/learn/wlan-board.sh), so no image carries it.
cp -a "$MODROOT/$KVER/." "$STAGE/lib/modules/$KVER/"
FW=$STAGE/lib/firmware/ath10k/QCA6174/hw3.0
mkdir -p "$FW"
cp "$TOP/downloads/linux-firmware/firmware-6.bin" "$TOP/downloads/linux-firmware/notice_ath10k_firmware-6.txt" "$FW/"
cp "$TOP"/downloads/linux-firmware/regulatory.db* "$STAGE/lib/firmware/"
# GPU: the A420 microcode the Adreno 418 runs
mkdir -p "$STAGE/lib/firmware/qcom"
cp "$TOP"/downloads/linux-firmware/{a420_pm4.fw,a420_pfp.fw,LICENSE.qcom} "$STAGE/lib/firmware/qcom/"
ln -sf busybox "$STAGE/bin/sh"
# /dev/console must exist before devtmpfs is mounted, or init has no stdout.
# The kernel's gen_init_cpio takes a text list, so no root is needed for the device node.
LIST=$TOP/out/initramfs.list
{
	cd "$STAGE"
	find . -mindepth 1 | sort | while read -r f; do
		p=${f#.}
		m=$(stat -c %a "$f")
		if [ -L "$f" ]; then echo "slink $p $(readlink "$f") 0777 0 0"
		elif [ -d "$f" ]; then echo "dir $p $m 0 0"
		else echo "file $p $STAGE$p $m 0 0"; fi
	done
	echo "nod /dev/console 0600 0 0 c 5 1"   # after "dir /dev"
} > "$LIST"
"$KOUT/usr/gen_init_cpio" "$LIST" | gzip -9 > "$TOP/out/initramfs.cpio.gz"
RAMDISK_SHA=$(sha256sum "$TOP/out/initramfs.cpio.gz" | awk '{print $1}')
MODULES_DEP_SHA=$(sha256sum "$MODROOT/$KVER/modules.dep" | awk '{print $1}')
INIT_SHA=$(sha256sum "$TOP/debian/initramfs/init" | awk '{print $1}')
RTCSTAGE_SHA=$(sha256sum "$STAGE/bin/rtcstage" | awk '{print $1}')
BUSYBOX_SHA=$(sha256sum "$TOP/out/busybox/busybox" | awk '{print $1}')
{
	echo "source_commit=$PROV_SOURCE"
	echo "config_sha256=$CONFIG_SHA"
	echo "release=$KVER"
	echo "image_gz_sha256=$IMAGE_SHA"
	echo "modules_dep_sha256=$MODULES_DEP_SHA"
	echo "init_sha256=$INIT_SHA"
	echo "rtcstage_sha256=$RTCSTAGE_SHA"
	echo "busybox_sha256=$BUSYBOX_SHA"
	echo "ramdisk_sha256=$RAMDISK_SHA"
} > "$TOP/out/INITRAMFS-PROVENANCE"
ls -la "$TOP/out/initramfs.cpio.gz"
