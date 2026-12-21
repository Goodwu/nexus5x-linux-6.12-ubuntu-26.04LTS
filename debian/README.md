# Debian 13 on Nexus 5X

This directory records the reusable parts of the Debian 13 Trixie arm64
userdata-root setup. It is an implementation reference, not a complete,
reproducible image builder or an end-to-end boot recipe.

## Evidence and limits

The recorded live setup reached Debian with systemd as PID 1 and `/` on
`/dev/mmcblk1p45[/linux]`, ext4 mounted read-write. The initramfs source in
[`initramfs/init`](initramfs/init) is the extracted init from ramdisk SHA-256
`19606c641da812ec70543ce113a72a82afdc3625f99b6a757c455de836db5b52`
(extracted init SHA-256
`ec9a2c4ddd2bf752ed326706b6e202fbf956210f15c3a5d5bc0c4e5e1314cf9b`) plus the
device-verified v7 staging branch that runs [`initramfs/rtcstage.c`](initramfs/rtcstage.c)
as PID 1 after `switch_root` (SHA-256 `4f771a48…`; see `docs/rtc.md`). The
staging branch falls back to `/sbin/init` if `rtcstage` is absent or cannot be
staged.
The local verification record says this ramdisk is identical to the one in
the a3 rescue image. The archive records successful a3 rescue boots into the
current Debian root, but does not independently prove every initramfs branch
or a fully cold, power-removed start. The normal handoff branch of this
`init` (unique `PARTNAME=userdata`, bind `/linux`, `switch_root`) has been
exercised on the phone since 2026-12-20: the 2026-12-21 baseline image built
from this directory was RAM-booted and flashed, reaching Debian with USB
NCM/SSH, Wi‑Fi and Bluetooth. The `stop` branches and a fully cold,
power-removed start remain unverified.

The NCM network values below reflect the corrected live configuration:
the gadget function is linked by an absolute configfs path, and networkd
matches the USB interface by MAC address. The inspection snapshots the
reconstruction was checked against are kept locally and are not published
here; they are not proof of what the final deployed files looked like either.
The archive records that the first relative configfs symlink failed, and
that the first Debian V3 lacked udev; both were corrected on the phone.
The service and gadget script here are a reusable reconstruction of that
behavior, not byte-identical copies of the final phone files.

## Root handoff

`initramfs/init` is intended for a BusyBox initramfs containing `mdev`,
`mount`, `switch_root`, and the standard mount helpers. It scans sysfs for
exactly one `PARTNAME=userdata` partition rather than assuming an MMC device
number, waits at most about ten seconds, mounts ext4 read-write, bind mounts
`/linux` as the new root, and hands off to `/sbin/init` there. On an
unexpected state it reports to the console and sleeps; it does not run
`fsck`, format, or open an interactive shell.

The root directory is a subdirectory of Android's userdata ext4 filesystem.
The Linux root namespace hides sibling userdata paths after handoff, but
this is not storage isolation: ext4 metadata and the journal are shared, and
a privileged process can still access the underlying block device. Normal
systemd operation writes logs, configuration, package updates, and other
root filesystem data. A recoverable `/linux` directory is not a backup of
all Android userdata. No formatting or other partition changes are part of
this scheme.

## USB NCM debug link

Install `systemd/nexus-usb-ncm.service` and
`libexec/nexus-usb-ncm-gadget` under the paths shown by the service, and put
`network/10-usb-ncm.network` in `/etc/systemd/network/`. The root must have
udev and the systemd components used here; the live fix installed verified
udev, then verified dbus and dependencies, and confirmed `udevd`, networkd,
dbus, and SSH active after reboot. Ensure the target kernel supplies the
configfs gadget, NCM function, and a usable UDC. The service waits up to four
seconds for a UDC and uses an absolute symlink for the NCM function.

The recorded live test obtained `172.16.42.2` by DHCP on the Mac and used
`172.16.42.1` on the phone. Public-key SSH and sudo worked. This proves a
working debug path in those observed boots, not repeatable enumeration for
every cable, host, or cold start. The checked-in service reconstruction has
not itself been installed or tested on the phone.

TTY1 passwordless automatic login and passwordless sudo were enabled for
debugging in the live root. Anyone with local keyboard access could obtain
root through sudo. This repository deliberately includes no authorized SSH
key, password, host key, machine identity, firmware `board.bin`, or other
device identity. Recreate access credentials out of band and remove automatic
login and unrestricted debug sudo before treating a deployment as secure.

## Build and validation gaps

The original Debian root was created from official Debian debootstrap sources
and then modified on the phone: udev, dbus, debug login, network setup, and
other packages/configuration were added at different stages. The original
debootstrap result plus these notes is not a complete reproducible build
recipe. The final phone root archive was not available here for an
independent file-by-file export, and this directory does not contain its
package lock, full package manifest, kernel build inputs, or boot-image
assembly process.

Observed: systemd PID 1, read-write `/linux` root, USB NCM, Mac DHCP, SSH,
sudo, and service activation after a reboot. Recorded separately: the Wi-Fi
interface appeared after a normal reboot, and a `hostapd` + `dnsmasq` access
point (SSID `Nexus5X-Router`, WPA2, channel 6, installed on the phone and
never captured into this repository) later accepted a real client, served a
DHCP lease and answered pings, including after a reboot. That is LAN
connectivity only: it does not establish WAN routing, NAT, or internet
access, and no hostapd or dnsmasq configuration is shipped here. RPM
timeouts were intermittent.

Not established: complete power-removal cold boot, stable USB enumeration
across repeated boots/re-plugs, sustained operation, safe simultaneous
charging and USB Host, internet routing, or complete reproducibility from a
clean checkout. The motherboard's userdata is shared with Android and was
not backed up as part of this project.

## Overlay and rootfs reference (from the radio reproduction work)

A later reproduction pass added a public reference configuration for the
base system and the wireless setup. All paths below are relative to this
directory:

- [`overlay/`](overlay/) — the USB NCM, network, and credential-free
  wpa_supplicant reference files plus the Bluetooth modules-load file, default
  address service, and its helper; see
  [`packages/base-packages.list`](packages/base-packages.list) for `bluez`,
  `firmware-atheros` and `nftables`.
  This is a **public rebuild reference configuration, not a byte-for-byte
  backup** of the files that existed on the phone; package versions and
  credentials are not locked. How to install them in an isolated
  environment: [`docs/USAGE.md`](docs/USAGE.md). Limits of the isolation
  testing: [`docs/VALIDATION.md`](docs/VALIDATION.md).
- [`docs/ROOTFS.md`](docs/ROOTFS.md) — Wi‑Fi firmware handling in a
  disposable rootfs (divert before install), per-device board data and
  Bluetooth address rules, and the verified module layout (the ramdisk
  carries no modules; the ~720 `.ko` live in the persistent rootfs under
  `/lib/modules/<release>/`).
- [`docs/`](docs/) index of the above.
- [`../scripts/guard/wlan-board-guard.sh`](../scripts/guard/wlan-board-guard.sh)
  and [`../docs/wifi-board-data.md`](../docs/wifi-board-data.md) — an
  optional rootfs-side guard that re-verifies the per-device board file
  against the vendor partition before each `ath10k_pci` load. **The guard
  script has never been run on a device**; it ships as reviewed reference
  code only.

The overlay reproduces the USB NCM values already described above
(`172.16.42.1/24`, fixed local MAC, single-address DHCP) from the same
reconstruction, so the two sets of files stay consistent. None of these
files contain per-device board data, Bluetooth addresses, pairing keys, or
network credentials.
