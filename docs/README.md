# Documentation index

This directory collects verified field and build records that complement
the code in this fork. Every document starts with a **Status** line:
`Tested on device`, `Compiled only`, or `Not run` describe different
evidence levels — a compile success is never a device result.

## Topic documents

| Document | Status summary |
|---|---|
| [rpm-scaling-before-handover.md](rpm-scaling-before-handover.md) | One-line msm8992 RPM clock patch; 30/30 directed RAM-reboot acceptance (not per-ACK proof, not a controlled trial); PCIe tracked separately; affects all msm8992 boards. |
| [bluetooth.md](bluetooth.md) | QCA6174 BT over UART: DTS (in `dts/`), LE config fragment, one RAM-boot session with discovery, coexistence, and keyboard pairing; open automation gaps listed. |
| [wifi-board-data.md](wifi-board-data.md) | Wi‑Fi board-data findings (factory `bdwlan30.bin` required on this device) and the never-run-on-device `wlan-board-guard.sh` reference script. |
| [charging.md](charging.md) | Five read-only charging/FG/BCL/VADC/SMB1358 drivers, DT nodes, three measured boots, DTB synthesis via fdtoverlay + FDT NOP; uncalibrated boundaries spelled out. |
| [rtc.md](rtc.md) | RTC v7 four-patch series: PID-1-triggered wall-clock restore, flashed to p37 and acceptance-tested on device. |

## Reference material

- [upstream-README.md](upstream-README.md) — verbatim copy of the upstream
  project README (Ubuntu 26.04 RAM-boot experiment) this fork inherits its
  kernel patch set from. It describes the upstream experiment, not this
  fork's Debian setup. Its historical relative links are intentionally kept
  unchanged: the note at the top says to resolve them against the repository
  root or use the pinned upstream URL; `patches-mesa/` and the upstream
  `releases` page are not fork deliverables.
- [`../debian/README.md`](../debian/README.md) — Debian 13 setup reference,
  including the overlay/rootfs reference section from the radio
  reproduction work (`debian/docs/USAGE.md`, `debian/docs/ROOTFS.md`,
  `debian/docs/VALIDATION.md`).

## Not documented here (by design)

Per-device data (Wi‑Fi board files, Bluetooth addresses, pairing keys,
machine identity, partition images) is never published in this fork. The
Bluetooth and Wi‑Fi kernel patches/config fragments live with the `patches`
and `config` work, not in this directory.
