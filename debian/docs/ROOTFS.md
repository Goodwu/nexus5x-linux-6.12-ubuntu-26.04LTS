# Debian rootfs: wireless firmware and per-device data

Status: The dpkg mechanics were verified on an isolated ARM64 copy. The
same packages and per-device data rules were then applied by hand to the
reference phone's existing Debian root (firmware-atheros, bluez, the
device's own Wi‑Fi board file and Bluetooth address), where Wi‑Fi and
Bluetooth work. A rootfs built from scratch with this recipe has never been
booted end to end.

This document consolidates two records from the radio reproduction work:
the manual Wi‑Fi firmware steps inside an isolated Debian root, and the
rules for per-device data (board file, Bluetooth address). It contains no
real device's Wi‑Fi board file, Bluetooth address, pairing keys, or network
credentials. When you build a rootfs you must supply, from your own trusted
source, the board file for that specific device and an independently
recorded SHA-256; a synthetic file only validates file operations and is not
radio calibration data.

## Module location: verified layout

A claim that the production ramdisk carries `/lib/modules` is wrong and is
corrected here: the ramdisk actually deployed (SHA-256
`62133dae…`) unpacks to only **24 cpio entries** — `/init`, busybox with its
links, the static `rtcstage` binary, device nodes, and empty directories.
It contains **no `.ko` files, no `lib/modules/` tree, no `modprobe`, and no
`lib/firmware/`** (in particular no ath10k firmware and no `board.bin`).
The ~720 `.ko` modules for the Bluetooth candidate live in the persistent
rootfs under `/lib/modules/<release>/`. Module loading therefore happens
after `switch_root`, from the rootfs (`systemd-modules-load`/udev +
`/lib/firmware`), not from the initramfs.

Because the candidate kernels use `CONFIG_MODVERSIONS=n`, an identical
release or vermagic does not prove module ABI compatibility between
different builds: the kernel image, DTB, and the complete module tree must
come from one build, and modules from the old system must not be mixed in.

When installing a module tree into a usr-merged Debian root, do not archive a
top-level `lib/` directory into `/`. GNU tar can replace an existing
`/lib -> usr/lib` directory symlink with a real directory. Archive the contents
of the exact release directory instead, create the target under
`/usr/lib/modules/<release>`, and then run `depmod` for that release:

```sh
tar -C "$MODROOT/lib/modules/$KVER" -cf - . \
  | ssh phone 'sudo tar --no-same-owner -xf - -C /usr/lib/modules/'"$KVER"
```

Before extraction, verify the root's `/lib` symlink and that the release target
does not already exist. This avoids depending on non-portable tar options such
as `--keep-directory-symlink`.

## Wi‑Fi firmware: divert before install (verified scenario)

Historical field checks showed that Debian `firmware-atheros 20250410-2`
ships `ath10k/QCA6174/hw3.0/firmware-6.bin` byte-identical to the file that
was valid on the phone, and the package also carries QCA Bluetooth firmware.
The generic board files in the package, however, behaved very badly on this
device; restoring the board data taken from the same phone's vendor
partition brought 5 GHz Wi‑Fi back (see below). That file must not be
distributed as a generic file.

The following procedure was validated on an isolated Debian trixie arm64
copy: a local, no-rename dpkg diversion of `board.bin` and `board-2.bin`,
then placing the per-device board file and installing the official
firmware package twice consecutively; the board file stayed untouched.
Mechanics and hashes are recorded in
[`VALIDATION.md`](VALIDATION.md) (dpkg diversion section). It only proves
dpkg behavior in a fresh copy — not future upgrades of other package
versions, firmware search paths, real RF, or boot ordering.

Constraints of that scenario:

- Only for a fresh, single-use Debian copy with no `firmware-atheros`
  package record, no existing board files, no `.distrib` files, and no
  existing diversions. Anything else: stop, back up, and design a migration
  instead of reusing this flow.
- ath10k may also read `board-pci-*.bin`, `pre-cal`/`cal`, files under
  `updates/`, or a custom `firmware_class.path`. The two diversions do not
  control those sources; review the actual load path before deployment.
- BlueZ is installed separately from the Debian trixie archive (historical
  field version `5.82-1.1`, unpinned here). Bluetooth addresses are not
  derived from firmware installation; see the next section.

## Per-device data and addresses

- Historical field record: this phone's factory Wi‑Fi board file came from
  the Android vendor partition (`firmware/bdwlan30.bin`) and is used as
  `ath10k/QCA6174/hw3.0/board.bin`. Replacing the Debian generic board file
  with it restored signal and connectivity. This observation is for one
  device and one environment; do not infer that every device differs, and
  do not claim all other causes were excluded.
- Field Bluetooth setup: after firmware initialization the controller
  reported an unconfigured state with a missing public address. The only
  address step is a read-only mount of the phone's `persist` partition
  (ro,noload) to read its factory `bdaddr.txt`, followed by the address service
  executing `btmgmt public-addr` automatically. That command **may write the controller's
  non-volatile memory and its persistence across reboots is unknown**; it
  must not be described as read-only, purely temporary, or side-effect
 free. The public overlay provides `bullhead-bluetooth-address.service`; the
 reference rootfs setup enables it. If the controller does not retain the
 address across reboot, the service reapplies the same address from persist on
 the next boot. Create `/etc/bullhead-bluetooth/address-provisioning.disable`
 and disable the unit to stop it.
- Per-device data (board files, Bluetooth addresses, pairing keys, network
  credentials, machine identity, partition backups) must never enter a
  repository or a public artifact. Each device gets only its own data, and
  The service reads each device's address from its own persist partition; no
  per-device address is stored in the repository or generic image.
