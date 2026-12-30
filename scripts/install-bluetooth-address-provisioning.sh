#!/bin/sh
# Install the per-device Bluetooth address provisioning overlay into a rootfs.
# Usage: scripts/install-bluetooth-address-provisioning.sh [ROOT]
set -eu

TOP=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
ROOT=${1:-/}

case "$ROOT" in
    /*) ;;
    *) echo "ERROR: ROOT must be an absolute path" >&2; exit 1 ;;
esac

SRC_EXEC="$TOP/debian/overlay/usr/local/libexec/bullhead-bluetooth-address"
SRC_UNIT="$TOP/debian/overlay/usr/lib/systemd/system/bullhead-bluetooth-address.service"
SRC_MODULES="$TOP/debian/overlay/etc/modules-load.d/bullhead-bluetooth.conf"
SRC_FG_MODPROBE="$TOP/debian/overlay/etc/modprobe.d/bullhead-pmi8994-fg.conf"
SRC_LED_EXEC="$TOP/debian/overlay/usr/local/libexec/bullhead-charging-led"
SRC_LED_UNIT="$TOP/debian/overlay/usr/lib/systemd/system/bullhead-charging-led.service"

for src in "$SRC_EXEC" "$SRC_UNIT" "$SRC_MODULES" "$SRC_FG_MODPROBE" "$SRC_LED_EXEC" "$SRC_LED_UNIT"; do
    [ -f "$src" ] || { echo "ERROR: missing overlay file: $src" >&2; exit 1; }
done

install -d "$ROOT/usr/local/libexec" \
         "$ROOT/usr/lib/systemd/system" \
         "$ROOT/etc/modules-load.d" \
         "$ROOT/etc/modprobe.d" \
         "$ROOT/etc/systemd/system/multi-user.target.wants"
install -m 0755 "$SRC_EXEC" "$ROOT/usr/local/libexec/bullhead-bluetooth-address"
install -m 0644 "$SRC_UNIT" "$ROOT/usr/lib/systemd/system/bullhead-bluetooth-address.service"
install -m 0644 "$SRC_MODULES" "$ROOT/etc/modules-load.d/bullhead-bluetooth.conf"
install -m 0644 "$SRC_FG_MODPROBE" "$ROOT/etc/modprobe.d/bullhead-pmi8994-fg.conf"
install -m 0755 "$SRC_LED_EXEC" "$ROOT/usr/local/libexec/bullhead-charging-led"
install -m 0644 "$SRC_LED_UNIT" "$ROOT/usr/lib/systemd/system/bullhead-charging-led.service"
ln -sfn /usr/lib/systemd/system/bullhead-bluetooth-address.service \
    "$ROOT/etc/systemd/system/multi-user.target.wants/bullhead-bluetooth-address.service"
ln -sfn /usr/lib/systemd/system/bullhead-charging-led.service \
    "$ROOT/etc/systemd/system/multi-user.target.wants/bullhead-charging-led.service"

if [ "$ROOT" = / ] && command -v systemctl >/dev/null 2>&1; then
    systemctl daemon-reload
fi

echo "Bluetooth address provisioning and Android-compatible charging LED installed under $ROOT"
