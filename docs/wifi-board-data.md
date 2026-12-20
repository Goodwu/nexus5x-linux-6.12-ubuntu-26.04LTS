# Wi‑Fi board data on Nexus 5X (QCA6174)

Status: Tested on device (firmware restore, one field session) / the guard
script itself: **never run on a device**.

## firmware-atheros conclusions (field evidence)

- Debian `firmware-atheros 20250410-2` ships
  `ath10k/QCA6174/hw3.0/firmware-6.bin` byte-identical (SHA-256
  `04d3bad5…`) to the firmware that was valid on the phone; the firmware
  body itself is fine.
- The **generic** board files from the same Debian package do not suit this
  device: with them in place, the 5 GHz link was unusable. The factory
  board file extracted from the phone's own vendor partition
  (`firmware/bdwlan30.bin`, used as
  `usr/lib/firmware/ath10k/QCA6174/hw3.0/board.bin`, field SHA-256
  `5a76ae61…`) restored the link: `wlp1s0` associated at 5180 MHz VHT80,
  signal ≈ −32 dBm, 10/10 gateway pings, and an HTTPS check returned 200
  (`research/bullhead-bluetooth-field/wifi-fw-restore-01.log`).
- Consequence: the per-device board file must come from that device's own
  vendor partition. **Never distribute the extracted `bdwlan30.bin` as a
  generic file** and never commit per-device board data, addresses, or
  credentials to a repository or public artifact.
- Build-side handling (divert `board.bin`/`board-2.bin`, then install the
  package with the per-device board file in place) is described in
  [`../debian/docs/ROOTFS.md`](../debian/docs/ROOTFS.md); its isolation
  test record is [`../debian/docs/VALIDATION.md`](../debian/docs/VALIDATION.md).

## The guard script (reference only — never run on a device)

[`../scripts/guard/wlan-board-guard.sh`](../scripts/guard/wlan-board-guard.sh)
(SHA-256
`4332075424720bf9455886973b66fc5f9c267b82f9a9dae5b9b75cddf1809f0a`, `sh
-n` clean) is an optional rootfs-side guard to run before each
`ath10k_pci` load:

- `sync` — mount the vendor partition read-only (`ro,noload`) at its own
  mountpoint (never touching foreign mounts; refuses if one is mounted
  rw), verify `firmware/bdwlan30.bin` against the pinned size and SHA-256
  stored in a root-owned config
  (`/etc/nexus-wifi-board-guard.conf` with `GUARD_SOURCE_SHA256=` and
  `GUARD_SOURCE_SIZE=`; the pin lives only in that config and is never
  logged), and atomically restore `/usr/lib/firmware/…/board.bin` (temp
  copy + verify + rename, both copies re-verified) when it differs.
- `check` — read-only verification, no changes.
- `load` — `sync`, then exec the real `modprobe --ignore-install ath10k_pci`,
  preferring the standard `/lib/modules/<release>` tree and using the
  `/run/bt` fallback tree only when the standard tree lacks ath10k for the
  running release.
- Fail-closed everywhere: any verification error exits non-zero and no
  module load happens; `board.bin` is never deleted. Runs hold an flock.
- It also fails closed on unexpected per-address override firmware
  (`board-pci-*.bin`, `pre-cal/cal-pci-*.bin`) unless allowlisted in the
  config.

**The guard script has never been run on a device.** It passed offline
design review (mount handling, atomic install, fail-closed paths, flock) —
that review, not a device run, is the basis for shipping it. Also note: the
header comment points to a `guard/README.md` design document that was
**not archived with the script**; it does not exist in this repository and
is not reproduced here. The behavior description above comes from the
script itself and its recorded intent.

Deployment note: the pin in the root-owned config must be generated from
the device's own extracted board file, per device.

## What was not done

- dpkg diversion on the phone was **not** performed: a field check
  (`wifi-board-divert-01.log`) showed `firmware-atheros` owning
  `board.bin`/`board-2.bin` with **no firmware diversions** on the device.
  The divert-before-install flow remains an isolated-copy procedure
  (see [`../debian/docs/VALIDATION.md`](../debian/docs/VALIDATION.md)).
- Per-device data is not, and must not be, checked into this repository:
  no `board.bin` content, no Bluetooth address, no pairing keys, no
  network credentials. Each device supplies its own data out of band.
