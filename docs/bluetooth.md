# Bluetooth on Nexus 5X (QCA6174 over UART)

Status: Tested on device — RAM-boot candidate, limited scope (see below);
nothing here ships as a persistent deployment.

## What exists in the fork

- DTS: the QCA6174 Bluetooth UART serdev node is already integrated in
  [`../dts/`](../dts/) (both `rev-10` and `rev-101` board files include the
  same Bluetooth overlay: `serial1 = &blsp2_uart2`, BLSP2 UART2 enabled with
  `uart-has-rtscts`, a serdev child with GPIO19 active-high enable and a
  fixed-clock consumer). The local 32.768 kHz `fixed-clock` is a **software
  model** for the `hci_qca` clock API only; it does not prove a physical
  clock on GPIO18. GPIO9 is the shared Wi‑Fi/BT power rail, not a
  Bluetooth-independent switch.
- Kernel config: the current offline baseline in
  [`config/baseline.config`](../config/baseline.config) has `CONFIG_BT_LE=y`,
  `CONFIG_BT_LE_L2CAP_ECRED=y`, `CONFIG_UHID=y`, `CONFIG_MODVERSIONS=n` and
  `CONFIG_LOCALVERSION="-base"` (SHA-256
  `24a512254678f747670229ba2a4a9a5526d804fc369052f617ec916966e77273`). The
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
  works. The current combined baseline enables `CONFIG_UHID=y`, but that
  combined configuration has not been booted or tested on the device.

## Not verified

- Reboot auto-recovery: the whole stack does **not** survive a reboot —
  the kernel is RAM-booted, the module tree lived in `/run/bt`, the
  firmware in `/run/bt-fw`; both are tmpfs and disappear. BlueZ and its
  config are persistent, but post-reboot controller/pairing recovery was
  never tested.
- Persistence of the `btmgmt public-addr` write across reboots (unknown;
  it is a vendor mgmt operation that may touch controller NVM).
- `Frame reassembly failed (-84)`: each of the two successful firmware
  downloads was accompanied by exactly one `-84` line; setup still
  completed. Root cause and long-term impact unknown. (A `-2` patch
  download failure appeared only once, before firmware was deployed.)
- GPIO18 physical clock: the DTS fixed-clock is a model; no electrical
  measurement of a 32 kHz waveform on GPIO18 exists.
- Long-term stability, data/audio profiles, rfkill behavior, and
  `hci_qca` failure-retry interactions with manual resets.

## Five open automation gaps for persistent deployment

Everything above was manual SSH work; no idempotent script or systemd unit
exists. For a persistent deployment these are undesigned and unimplemented:

1. Kernel/DTB on-disk scheme (currently one-shot `fastboot boot`; a reboot
   returns to the baseline).
2. Persistent module tree and a load service (currently `/run/bt` plus a
   manual `modprobe -d /run -S <release>`).
3. Firmware installed under `/lib/firmware/qca/` (currently the temporary
   `/run/bt-fw` search path).
4. Per-device BD address provisioning: an automatic read-only persist read
   plus `btmgmt public-addr` flow, and confirmation of its vendor-level
   persistence.
5. Recovery and rollback paths, including stop-signal monitoring
   (Wi‑Fi loss, GPIO9/19 mismatch, boot regression, new persistent RPM
   errors, zeroed/odd addresses, HCI timeouts or repeated resets).
