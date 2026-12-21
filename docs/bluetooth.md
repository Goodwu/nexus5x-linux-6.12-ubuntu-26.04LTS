# Bluetooth on Nexus 5X (QCA6174 over UART)

Status: Kernel/firmware/BlueZ flow and the persistent Debian userspace overlay
passed on the combined base image. A fresh reboot completed address provisioning,
powered hci0, and discovered nearby devices.

## What exists in the fork

- DTS: the QCA6174 Bluetooth UART serdev node is already integrated in
  [`../dts/`](../dts/) (both `rev-10` and `rev-101` board files include the
  same Bluetooth overlay: `serial1 = &blsp2_uart2`, BLSP2 UART2 enabled with
  `uart-has-rtscts`, a serdev child with GPIO19 active-high enable and a
  fixed-clock consumer). The local 32.768 kHz `fixed-clock` is a **software
  model** for the `hci_qca` clock API only; it does not prove a physical
  clock on GPIO18. GPIO9 is the shared Wi‑Fi/BT power rail, not a
  Bluetooth-independent switch.
- Kernel config: the current baseline in
  [`config/baseline.config`](../config/baseline.config) has `CONFIG_BT_LE=y`,
  `CONFIG_BT_LE_L2CAP_ECRED=y`, `CONFIG_UHID=y`, `CONFIG_MODVERSIONS=n` and
  `CONFIG_LOCALVERSION="-base"` (SHA-256
  `948a3139fcab3ddb5ceffbe066336b374de87aa3abae464cc182d3d7e14c0c3c`; it
  superseded the 2026-12-20 offline candidate `24a51225…`, see
  [`config/README.md`](../config/README.md)). The
  Bluetooth field candidate described below was an earlier `-bt` configuration;
  its separate reference patches are provenance material, not files to apply
  on top of this fork. The current DTS and config are already integrated in
  `dts/` and `config/`.
- Firmware: QCA rampatch/nvm files come from Debian `firmware-atheros`
  (see [`debian/docs/ROOTFS.md`](../debian/docs/ROOTFS.md)); the field
  device used `nvm_00440302.bin` / `rampatch_00440302.bin` for controller
  ID `0x00440302`.
- User space: BlueZ 5.82-1.1 (Debian trixie) plus 4 dependency packages
  were installed on the device rootfs with owner authorization;
  `bluetooth.service` enabled.

## Persistent userspace integration

The public overlay now carries the repeatable parts of the field setup:

- [`debian/packages/base-packages.list`](../debian/packages/base-packages.list)
  includes `bluez` and `firmware-atheros`. The latter must come from a Debian
  source with `non-free-firmware` enabled; QCA Rome files are not copied into
  this repository.
- [`debian/overlay/etc/modules-load.d/bullhead-bluetooth.conf`](../debian/overlay/etc/modules-load.d/bullhead-bluetooth.conf)
  loads `hci_uart` and `hidp` through the normal systemd module path.
- [`debian/overlay/usr/lib/systemd/system/bullhead-bluetooth-address.service`](../debian/overlay/usr/lib/systemd/system/bullhead-bluetooth-address.service)
  starts after BlueZ and is enabled with the reference rootfs setup.
- [`debian/overlay/usr/local/libexec/bullhead-bluetooth-address`](../debian/overlay/usr/local/libexec/bullhead-bluetooth-address)
  mounts `/dev/disk/by-partlabel/persist` as `ro,noload`, requires exactly one
  `bdaddr.txt`, validates the address, calls `btmgmt public-addr`, verifies that
  `public-address` is no longer missing, and runs `bluetoothctl power on`.
  Its noninteractive `btmgmt` calls receive an empty pipe because BlueZ 5.82
  can block when stdin is `/dev/null`.
- [`debian/overlay/usr/local/libexec/bullhead-charging-led`](../debian/overlay/usr/local/libexec/bullhead-charging-led)
  applies the Android `BatteryService` battery-light policy to the red and
  green LPG channels. It uses the existing read-only `pmi8994-fg` capacity
  provider: below 15% it shows solid red while charging and flashes red while
  unplugged; charging between 15% and 89% drives red and green together for
  yellow; `FULL` or 90% and above drives green; all other states are off.
  The service owns these two channels and clears them on exit.

The policy script was exercised with synthetic sysfs inputs at SOC 14, 15, 89,
and 90 for `Charging`, plus `Full` and low `Discharging` cases. On the current
phone, loading `pmi8994_fg_psy` exposed `pmi8994-fg/capacity`; with SOC 62 and
`battery/status=Not charging`, the service reported active, selected `none` on
both LED triggers, and held both brightness values at zero. Directly setting
both brightness values to 255 was accepted by the two LPG channels; optical
observation of the mixed color remains a separate physical check.

The reference rootfs setup enables the address service after installing the
overlay:

```sh
sudo install -d -m 0755 /etc/bullhead-bluetooth
sudo systemctl enable --now bullhead-bluetooth-address.service
```

The service reads the address only from the mounted Android `persist` partition;
it never stores the device address in the repository or a generic image. It
refuses a second persist mount, requires exactly one valid non-multicast
`bdaddr.txt`, and verifies the controller reports the same address after the
mgmt operation. If the controller has no address or a different address, the
service writes the persist address; if it already matches, it does not write.
If the controller does not retain the address across reboot, the next boot
re-applies the same address. No evidence shows that repeating this operation is
harmful. To disable it, create
`/etc/bullhead-bluetooth/address-provisioning.disable` and run
`sudo systemctl disable --now bullhead-bluetooth-address.service`. Pairing and
profile tests remain operator actions; this service does not pair devices or
copy pairing keys. The persist source, address format, mount, and controller
verification are fail-closed. Bluetooth power-on is best-effort after address
provisioning because BlueZ may complete controller hotplug asynchronously.

## What was verified on the device (one RAM boot session, 2026-12-19)

- Candidate kernel `6.12.112-…-bt-g35da693311a4-dirty` RAM-booted via
  `fastboot boot` (GNU build ID `3ec77e6f…`), no partitions flashed. QCA
  firmware download over UART completed: `QCA setup on UART is completed`.
- `hci0` present and `powered`; BlueZ active with `Powered: yes`.
- Controller address equals the factory address
  (`controller_address_matches_factory=yes`). The address came from a
  read-only (`ro,noload`) mount of the `persist` partition followed by one
  operator-run `btmgmt public-addr`; whether that write persists across
  reboots is unknown.
- Short discovery windows: LE (86 `dev_found` events, public and random
  address types) and BR/EDR inquiry (2 devices found) both worked.
- LE discovery ran concurrently with 5 GHz Wi‑Fi: 28/28 gateway pings, 0%
  loss, during the scan window.
- A Bluetooth 5.0 LE HID keyboard paired (Paired/Bonded/Connected, HID
  service resolved). The field candidate lacked `CONFIG_UHID`, so an
  out-of-tree `uhid.ko` built from that earlier candidate was temporarily
  loaded; input nodes appeared and the owner confirmed keyboard typing
  works. The current combined baseline enables `CONFIG_UHID=y`. That
  baseline (release `6.12.112-base-g307e1c475979`) was booted on the device
  on 2026-12-21: with the per-device address service installed, the QCA
  firmware set up, `hci0` came up `UP RUNNING`, BlueZ reported `Powered: yes`
  and discovery saw nearby devices. The keyboard path with the built-in
  `UHID` was not re-tested on that build.

## Not verified

- Long-term reboot stability beyond the verified fresh reboot, including
  repeated controller resets, remains untested.
- Persistence of the `btmgmt public-addr` write across reboots is unknown;
  if it is not persistent, the service reapplies the same factory address on
  the next boot.
- `Frame reassembly failed (-84)`: each of the two successful firmware
  downloads was accompanied by exactly one `-84` line; setup still
  completed. Root cause and long-term impact unknown. (A `-2` patch
  download failure appeared only once, before firmware was deployed.)
- GPIO18 physical clock: the DTS fixed-clock is a model; no electrical
  measurement of a 32 kHz waveform on GPIO18 exists.
- Long-term stability, data/audio profiles, rfkill behavior, and
  `hci_qca` failure-retry interactions with manual resets.

## Remaining deployment boundaries

1. Kernel/DTB on-disk scheme (currently one-shot `fastboot boot`; a reboot
   returns to the baseline).
2. The service's `btmgmt public-addr` write has not been proved persistent
   across reboot; reapplication on the next boot is supported.
3. Recovery and rollback paths, including stop-signal monitoring
   (Wi‑Fi loss, GPIO9/19 mismatch, boot regression, new persistent RPM
   errors, zeroed/odd addresses, HCI timeouts or repeated resets).
