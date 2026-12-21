# RTC: wall-clock persistence across reboots (v7)

Status: Tested on device — the v7 kernel was flashed to the device's boot
partition (p37) and passed its acceptance boots. Long-term and power-loss
behavior unverified.

Fork note (2026-12-21): the kernel side (patches 0026–0029) has been in this
fork from the start, but the initramfs side (`rtcstage`, see below) was not,
so every boot image built from this fork before that date restored the wall
clock from systemd's `/var/lib/systemd/timesync/clock` instead of the
persisted record (observed on the 2026-12-21 boot: about 10 minutes behind
until NTP). `debian/initramfs/init` now carries the v7 staging branch and
`debian/initramfs/rtcstage.c` is built by `scripts/build-initramfs.sh`. The
resulting Linux boot image (`boot-rev-10.img`, SHA-256 `abf4b4fd…`) was
packed into the 3-second LK package and flashed to the reference device on
2026-12-21 (`fastboot flash boot`, 32 MiB package SHA-256 `885775be…`,
read-back matched): `dmesg` shows `hctosys: wall clock advanced from
persisted RTC` at 4.46 s, PID 1's first journal entry at 7.0 s is within
3 ms of the NTP-corrected clock, systemd did not set the clock itself, and
NTP only contacted its server at 112 s. The PMIC counter kept counting
across the reboot and the bootloader (6428 raw ticks for 6428 s), and the
11-minute NTP→RTC commits continued after the first sync.

Write side while running: `config/baseline.config` sets
`CONFIG_RTC_SYSTOHC=y` with `RTC_SYSTOHC_DEVICE="rtc0"`, so once NTP is
synced the kernel's 11-minute mode (`sync_hw_clock()` in `kernel/time/ntp.c`)
calls the RTC set-time path about every 11 minutes. On this driver that
commits a new `raw_anchor`/`offset` record — one `trusted.*` xattr replace
plus a directory fsync on the verified root — and never writes the PMIC.
Observed on the reference device on 2026-12-21: commits at 20:56:22,
21:07:21 and 21:18:22 (659 s and 661 s apart), each re-anchoring the PMIC
counter, which drifted by at most 1 s per interval. systemd-timesyncd itself
never writes the RTC; there is no userspace `hwclock` writer in the overlay.

## The v7 four-patch series

The v7 source is packaged as four patches against Linux baseline
`35da69331`, importable with `git am` (verified: all four apply with no
fuzz or rejects, and reverse-applying reproduces the frozen v7 tree
byte-for-byte):

| Patch | Content | SHA-256 |
|---|---|---|
| 0001 | Bullhead RTC offset persistence backend + interface header (xattr storage, `trusted.*`, CRC32C, 40-byte records) | `71769c82…` |
| 0002 | `rtc-pm8xxx.c`: read-only PMIC RTC driver plus Kconfig/Makefile wiring | `fc2cc259…` |
| 0003 | Restore the wall clock from the persisted offset (timekeeping integration) | `e13cca01…` |
| 0004 | v7 increment: PID-1-triggered restore, fixed UTC gates removed | `6e32ebcd…` |

Series scope: RTC persistence, the RTC driver, and Kconfig only. The
hardware RTC is treated as read-only by the driver (the PMIC RTC cannot be
trusted across power loss, so the persistent record lives in the root
filesystem's xattrs on the verified root UUID instead, fail-closed if the
configured UUID is wrong or empty).

Key v7 runtime semantics:

- The backend never writes the clock by itself; the v6 background worker
  is gone. The only set-time entry point is
  `/sys/class/rtc/rtc0/hctosys_try` (mode 0200, write-only).
- **PID 1 triggers the restore**: the store rejects callers that are not
  global PID 1 or lack `CAP_SYS_TIME`. A set is accepted only if the
  candidate strictly leads the current wall clock by more than 2 s
  (forward-only, no backward jumps), within a 120 s window from timekeeping
  init, and at most once per boot.
- A boot-level closed latch: timeouts, terminal failures, accepted sets,
  and successful claims all close the boot's eligibility; late READY or
  re-registration does not revive it.
- Claim is bound to the verified PID 1 root path and backend generation;
  mismatch returns `-ENODEV` (latch preserved). Only retryable `-EAGAIN`
  before the claim is returned to user space.
- Raw-counter checks run in the order: existing `raw_now < raw_anchor`
  rollback latch first, then rejection of `raw_now == 0` (without latching
  — possibly just a RTC that has not started). Zeroed anchor records remain
  unrecognizable after a reset (v6 boundary, unchanged).
- The fixed UTC floor/bootstrap/ceiling config symbols are kept defined but
  hidden with values that make the old gate code inert (`MIN_UTC`
  2025-01-01Z remains the visible floor); validity now rests on raw checks,
  `MIN_UTC`, and claim validation. The scheme does not authenticate the
  time source and does not defend against a privileged writer of the
  `trusted.*` xattr.
- Kconfig dependencies: `CONFIG_RTC_DRV_PM8XXX=y`,
  `CONFIG_RTC_DRV_PM8XXX_BULLHEAD_PERSIST=y`, `RTC_INTF_SYSFS` (needed by
  the sysfs trigger), plus `CONFIG_CRC32`/`OF`/`BLOCK`. The target root's
  ext4 UUID must be set locally for the deployment; never copy another
  device's UUID.

## PID 1 trigger: `rtcstage` in the initramfs

The kernel cannot perform HCTOSYS at registration time (the backend is not
READY yet), so v7 adds a non-kernel initramfs increment: a statically
linked `rtcstage` binary is staged by `/init` into `/run/rtcstage` and
installed as the `switch_root` init, i.e. it runs as **PID 1** after
`switch_root`, triggers `hctosys_try` (retry budget 5 s for *issuing*
writes, not a hard latency bound), then `exec`s `/sbin/init` — or prints
FATAL and pauses forever if exec fails (PID 1 must not exit). The v7
`/init` change over v6 is exactly the staging branch (explicit busybox
`cp`/`chmod` paths, both must succeed), falling back to the old behavior
on failure.

In this fork the increment is `debian/initramfs/init` (byte-identical to the
device-verified `init.v7`, SHA-256 `4f771a48…`) and
`debian/initramfs/rtcstage.c` (SHA-256 `ef4e5459…`, the same source as the
deployed v7 ramdisk), compiled by `scripts/build-initramfs.sh` with
`aarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -Werror` into
`/bin/rtcstage`; its binary hash is recorded as `rtcstage_sha256` in
`out/INITRAMFS-PROVENANCE`. The fork ramdisk additionally carries the
kernel modules and firmware, so it is larger than the research ramdisk.

The deployed v7 research ramdisk (SHA-256 `62133dae…`, 1,457,817 B) had 24
cpio entries: `/init`, busybox and its links, `rtcstage` (binary SHA-256
`56664c81…`), device nodes, and empty directories — no modules, no firmware.

## Deployment and acceptance on the device

- The v7 p37 image (`REVIEW-ONLY-v7-f1ffa9f5-32MiB.img`, SHA-256
  `8d73c4ef9200b4f50eaa69eee11d15102a14f4d9de120e1c82f6b7d21a6dec0b`)
  was flashed once with `fastboot flash boot` (log shows both send and
  write OKAY, exit 0); a post-flash read-back of p37 matched the image
  SHA. Kernel build ID `ed1a7b1b…`, kernel `#10`.
- Acceptance boots (2026-12-18): boot 1 (network up) — kernel log shows
  `hctosys: wall clock advanced from persisted RTC` at 3.753 s, systemd
  did not set the clock itself, `time-set.target` at 7.47 s, NTP sync at
  45.9 s, sys clock/RTC/host difference ≤ 1 s; boot 2 (no network) —
  hctosys completed at 3.794 s, NTP synced 45.8 s after Wi‑Fi came up,
  difference ≤ 1 s. Exactly one hctosys log line per boot;
  `/sys/class/rtc/rtc0/hctosys_try` permission 0200 confirmed.
- Model tests 21/21 and real-C stub tests 5/5 passed for the backend/driver
  logic during development.

## Not verified

- Full power removal: the PMIC-RTC-reset path (raw counter zeroed) is
  covered only by model/stub tests, never on hardware.
- Suspend/resume wall-clock keeping has never been tested (since v6).
- Long-term drift of the persisted offset across many boots.
- The post-first-calibration read window (ordinary reads can briefly return
  `-ENODATA` before the asynchronous reload completes) was not reproduced
  on the device.
- The v7 research image's kernel build and acceptance boots are documented
  from the archived W7 records, not re-run here. The fork image with
  `rtcstage` (above) was built with `scripts/build-initramfs.sh` and
  `scripts/build-bootimg.sh`, packed with `scripts/pack-lk32m.py` and
  flashed once on 2026-12-21; one boot was observed. A second boot with the
  network down (to show the restore alone brings the clock up) and the
  long-term behaviour across many boots were not repeated on the fork image.
