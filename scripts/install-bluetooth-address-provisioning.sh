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

for src in "$SRC_EXEC" "$SRC_UNIT" "$SRC_MODULES"; do
    [ -f "$src" ] || { echo "ERROR: missing overlay file: $src" >&2; exit 1; }
done

install -d "$ROOT/usr/local/libexec" \
         "$ROOT/usr/lib/systemd/system" \
         "$ROOT/etc/modules-load.d" \
         "$ROOT/etc/systemd/system/multi-user.target.wants"
install -m 0755 "$SRC_EXEC" "$ROOT/usr/local/libexec/bullhead-bluetooth-address"
install -m 0644 "$SRC_UNIT" "$ROOT/usr/lib/systemd/system/bullhead-bluetooth-address.service"
install -m 0644 "$SRC_MODULES" "$ROOT/etc/modules-load.d/bullhead-bluetooth.conf"
ln -sfn /usr/lib/systemd/system/bullhead-bluetooth-address.service \
    "$ROOT/etc/systemd/system/multi-user.target.wants/bullhead-bluetooth-address.service"

if [ "$ROOT" = / ] && command -v systemctl >/dev/null 2>&1; then
    systemctl daemon-reload
fi

echo "Bluetooth address provisioning installed under $ROOT"
