# Documentation index

This directory collects verified field and build records that complement
the code in this fork. Every document starts with a **Status** line:
`Tested on device`, `Compiled only`, or `Not run` describe different
evidence levels — a compile success is never a device result.

## Topic documents

| Document | Status summary |
|---|---|
| [rpm-scaling-before-handover.md](rpm-scaling-before-handover.md) | One-line msm8992 RPM clock patch; 30/30 directed RAM-reboot acceptance (not per-ACK proof, not a controlled trial); PCIe tracked separately; affects all msm8992 boards. |
| [bluetooth.md](bluetooth.md) | QCA6174 BT over UART: DTS/config, field validation, and Debian userspace integration for modules, BlueZ, firmware, and per-device address provisioning. |
| [wifi-board-data.md](wifi-board-data.md) | Wi‑Fi board-data findings (factory `bdwlan30.bin` required on this device) and the never-run-on-device `wlan-board-guard.sh` reference script. |
| [charging.md](charging.md) | Four read-only charging drivers plus one DT patch, three measured boots, corrected BCL/SMB1358 binding, DTB synthesis details, and uncalibrated boundaries. |
| [rtc.md](rtc.md) | RTC v7 four-patch series: PID-1-triggered wall-clock restore via the initramfs `rtcstage` helper (in this fork since 2026-12-21), the kernel's 11-minute NTP→RTC commits, flashed to p37 and acceptance-tested on device. |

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
