# Debian 13 Trixie on the LG Nexus 5X (bullhead)

This repository is a Debian 13 Trixie ARM64 project for the LG Nexus 5X (bullhead, Snapdragon 808 / MSM8992). It is forked from [`kaiwalyakhasnis/nexus5x-linux-6.12-ubuntu-26.04LTS`](https://github.com/kaiwalyakhasnis/nexus5x-linux-6.12-ubuntu-26.04LTS) at commit [`8ec83c6`](https://github.com/kaiwalyakhasnis/nexus5x-linux-6.12-ubuntu-26.04LTS/commit/8ec83c6).

The fork inherits the upstream Linux **6.12.112** kernel work and its device support materials. Debian runs headless, with its ext4 root filesystem at `/linux` on the phone's userdata partition, mounted read/write. Android and Debian therefore share userdata storage. This is an experimental device project; the Debian root filesystem build and installation on the phone do not yet have a complete, reproducible procedure. Do not treat the inherited Ubuntu scripts as a Debian one-click build.

- [Debian setup and current instructions](debian/README.md)
- [Local patches 0026–0039 and their status](patches/README.local.md)
- [Baseline kernel configuration and module set](config/README.md)
- [Upstream README (Ubuntu 26.04 experiment)](docs/upstream-README.md)

## What has been tested

The following was observed on the device while the Debian root was brought up
(December 2026; see [debian/README.md](debian/README.md) for what each claim
rests on):

- Debian boots headless with systemd.
- USB NCM networking provides SSH access.
- A Wi-Fi access point (`hostapd` + `dnsmasq`, installed on the phone at the
  time and not part of this repository) accepted a real client with WPA2,
  served it a DHCP lease, and answered pings; it came back after a reboot.
  This is LAN connectivity only.

WAN routing, NAT, and reliable power behavior have not been verified. The inherited RPM/SMD timeout (when RPM does not respond during boot, RPM-backed regulators are unavailable and hardware such as the panel or CPU frequency scaling may not initialize correctly) is mitigated by this fork's patch 0038, which requests RPM clock scaling before the handover; the device owner accepted it after 30 directed RAM reboots (see [docs/rpm-scaling-before-handover.md](docs/rpm-scaling-before-handover.md)). That is not a randomized comparison or a long-term fix; do not infer that Debian integration has solved the inherited issue.

Also on 2026-12-17, USB behavior was exercised over 20 soft-reboot trials in each of the LK and Linux paths. Those trials do not resolve the USB VBUS and host-mode lifecycle problem; its behavior across device/host transitions remains unresolved. These observations are limited to the tested device and conditions.

## Persistent LK dual boot

Persistent dual boot uses the bullhead-specific [`lk2nd` `bullhead-dualboot` branch](https://github.com/Goodwu/lk2nd/tree/bullhead-dualboot). See its [dual-boot documentation at commit `83108a35761e7e09613d0cf398e7fffb66c79227`](https://github.com/Goodwu/lk2nd/blob/83108a35761e7e09613d0cf398e7fffb66c79227/Documentation/bullhead-dualboot.md).

The design replaces the stock **32 MiB `boot` partition layout** with a coordinated layout containing the LK payload, Android boot image, Linux boot image, and a descriptor. It is not a standalone LK image installation: writing only `lk2nd.img` to `boot` omits the other required slots and descriptor and can destroy the boot layout. Preserve a verified backup of the original `boot` partition and understand the complete layout and recovery path before changing it. This README intentionally provides no installation or image-wrapping command that has not been verified for this fork.

At the LK menu, **Volume Up selects Linux** and **Volume Down selects Android**. The current 32 MiB candidates use the sealed LK input recorded under [`lk2nd/`](lk2nd/README.md), from LK2nd commit `83108a35761e7e09613d0cf398e7fffb66c79227`. It displays `No key: Linux in 3 seconds`; the source snapshot includes the per-second menu callback. The visible digit redraw still needs an independent screen recording on this panel. The LK documentation says a key held longer than 600 ms or a second, different key cancels selection and falls back to Android. Invalid descriptor data, unreadable Linux image data, a CRC mismatch, or an invalid Linux boot header also falls back to Android. Short key presses may be missed during a slow screen redraw.

`scripts/pack-lk32m.py` preserves the sealed LK outer image and Android slot byte-for-byte. It replaces the Linux slot and rewrites the `N5XDBT0` descriptor. Repacking a different Linux kernel therefore cannot change the LK menu implementation; the sealed 3-second base and its source snapshot are part of the current candidate provenance.

## Inherited upstream work and limitations

The upstream project contains the Linux 6.12.112 kernel/device work, source-fetching and build scripts, and extensive Ubuntu 26.04 experiment notes. The original Ubuntu README, with its feature table, the description of every kernel patch and the attribution of patches borrowed from [oneplus2-mainline](https://github.com/luvingiane/oneplus2-mainline), is kept unchanged at [docs/upstream-README.md](docs/upstream-README.md). Its Ubuntu instructions and tools are retained as historical upstream material; they do not document a Debian root build or Debian installation workflow for this fork.

The upstream build scripts reset/clean generated trees and build the upstream RAM-boot image. They do not by themselves create and install the Debian root filesystem described here. Treat inherited commands and artifacts according to their original Ubuntu/RAM-boot context, and check the linked Debian and local patch notes for the current state. This fork's own patches (`patches/0026`–`0038`) are applied automatically by `scripts/prepare-kernel.sh`; see [patches/README.local.md](patches/README.local.md) for what each group does and what has actually been verified.

The follow-on baseline is the full trim-derived configuration in
[`config/baseline.config`](config/baseline.config), built by
[`scripts/build-baseline.sh`](scripts/build-baseline.sh). That single entry
point fetches pinned sources, builds the kernel and BusyBox, installs the exact
release's modules, generates the Debian handoff initramfs, and then creates the
fastboot images. Provenance checks refuse to mix a different source commit,
config, release, Image.gz, modules.dep, or firmware manifest. It keeps the
trim charging/RTC, USB NCM and ath10k support, and adds the Bluetooth LE/UHID,
ASIX USB NIC, three read-only charging modules, and minimal nftables modules
needed by the later work. The 2026-12-20 offline build produced Image.gz and
422 modules with exit code 0; the 2026-12-21 rebuild (patches 0001–0039,
423 modules) was RAM-booted and then flashed to the reference device. An
earlier compiled image had reused a historical experimental ramdisk; builds
must use `build-baseline.sh`, whose provenance checks refuse to mix a
kernel, modules, initramfs or firmware that do not match the recorded ones.

To additionally assemble 32 MiB LK2nd boot-partition candidates, pass an
explicit sealed LK/Android outer image:

```sh
scripts/build-baseline.sh --lk-base /path/to/sealed-32MiB-lk-image.img
```

This produces `out/lk32m-rev-10.img` and `out/lk32m-rev-101.img`. The fork
contains the pinned Bullhead menu source snapshot but not a complete LK2nd build
tree; `scripts/pack-lk32m.py` preserves the provided sealed LK outer and Android
slot, replaces only the Linux slot, and rewrites the `N5XDBT0` descriptor.
Without `--lk-base`, the standard build still
produces the complete kernel, modules, initramfs, DTBs, and RAM-boot images.

Important inherited hardware limitations remain:

- The two Cortex-A57 cores join late and run without Spectre-v2 mitigation and A57 errata workarounds; erratum 832075 can rarely hang a core.
- There is no IOMMU support for the GPU. The GPU uses a contiguous memory carveout, and a process allowed to submit GPU work can access all system RAM.
- The RPM/SMD timeout can leave RPM-backed regulators unavailable at boot, as described above.
- Bluetooth, modem, audio, camera, sensors, battery/charging, and RTC support are not established by the inherited upstream work; RTC, USB instrumentation, read-only charging drivers, the charging LED trigger and an experimental RPM clock change are carried by this fork's patch series `patches/0026`–`0039` with their own test records (see [patches/README.local.md](patches/README.local.md)). Bluetooth DTS support lives in the `dts/` directory.

The project remains experimental. The status above distinguishes device observations from inherited source and documented design; untested behavior should not be treated as working.
