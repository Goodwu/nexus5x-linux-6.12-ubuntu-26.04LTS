# Baseline offline build result

Status: **clean-entry build completed; RAM boot and rev-10 LK flash exercised on the target phone**.

Date: 2026-12-21 (Asia/Shanghai)

## Inputs and provenance

- Kernel source: `linux-6.12.112.tar.xz` from kernel.org, verified by `scripts/fetch-sources.sh`.
- Final source commit: `307e1c4759791c08dfe9a73cccbf239bf8632527`.
- Final configuration: [`baseline.config`](baseline.config), SHA-256 `948a3139fcab3ddb5ceffbe066336b374de87aa3abae464cc182d3d7e14c0c3c`.
- Kernel release: `6.12.112-base-g307e1c475979`.
- Final build directory: OMV clean isolation `nexus5x-public-fork-clean-20261221`.
- Standard entry: `./scripts/build-baseline.sh`; `olddefconfig` was idempotent (`No change to .config`).

The final input includes patch `0039-power-supply-pmi8994-status-and-led-provider.patch`, the LPG/charger-status DTS nodes, and `CONFIG_CHARGER_PMI8994_STATUS=m`.

## Final artifacts

- `Image.gz`: SHA-256 `7593f416dda542a78aba0cc31c65e0df9f50a32dce53512149aa7490389df61f`.
- `initramfs.cpio.gz`: SHA-256 `d6b4442fb38b8d0f9364a97ca212860e9e0d1b3643077d40852d08036b8a5125`.
- Module count: `423` `.ko` files.
- `modules.dep`: SHA-256 `1aa2547f15f7f61521b3ae898d99cb391fedde084870d31c8a44d71eced10d73`.
- `leds-qcom-lpg.ko`: SHA-256 `2ebc2fed457801e3aa651dc228dff13f19bbeb04f002d53427933b7d50ca5a5a`.
- `pmi8994_charger_status.ko`: SHA-256 `07e0d3d1d8101660f975ed844c0069e8dea58f23813df9dc3e04e37b51792f28`.
- rev-10 DTB: SHA-256 `f0ab1fb047c742f95c3edf1de1e894751f292879b972a7e52e53cfc2e97b8d41`.
- rev-101 DTB: SHA-256 `e6ffc2b8de64d3c9028e4bc6e3d5996277ceefe0305c2f8534155839fdc2e5db`.
- `boot-rev-10.img`: 16,334,848 bytes, SHA-256 `5ee0af398302504baed43b29369b07aa4fd210c73a9de1fe8dadc6a59a13b9e7`.
- `boot-rev-101.img`: 16,334,848 bytes, SHA-256 `a4d53e60eeef502773c378844d0366dc8ac8a17a99a5e3cd9d6e5561a58889ff`.

## 32 MiB LK candidates

The LK packages use the 3-second sealed outer image `p37-PREIMAGE-0f581d4c.img`, SHA-256 `0f581d4c1f8954dd65b3e8847e19788381c6605ee18ad6698e6587f1ebc0a2ea`. `pack-lk32m.py` preserves the LK/Android outer and replaces only the Linux slot plus `N5XDBT0` descriptor.

- `lk32m-rev-10.img`: exactly 33,554,432 bytes, SHA-256 `cf8f08dd1b9c03a70595ab596b0b1e6f0c0f47eb585c8ff5bdc85d441930dbab`.
- `lk32m-rev-101.img`: exactly 33,554,432 bytes, SHA-256 `d099573bbc005f75bdb300b89f3cb28d422b9e39e6ccafd67558fdd9959937d0`.

The sealed LK menu is the current 3-second candidate and contains `No key: Linux in 3 seconds`. The pinned LK2nd source snapshot is under `lk2nd/`; a complete LK2nd build tree is still required to rebuild the sealed outer image. The visible digit redraw has not been independently recorded on the target panel.

## Device evidence

The physical phone is `LG Nexus 5X rev 1.0`, so rev-10 was selected.

- `fastboot boot boot-rev-10.img`: send and boot both returned `OKAY`.
- 423 modules were installed for the matching release; `depmod` and `modprobe` succeeded.
- `pmi8994_charger_status` and `leds_qcom_lpg` loaded.
- `battery`/`usb` power supplies and `green:indicator`/`red:indicator` LEDs appeared.
- Green selected `[battery-full]` at brightness 255 while battery status was `Full` and USB was online; red selected `[battery-charging]` at brightness 0.
- An earlier 5-second LK package was flashed to `boot`; the current 3-second package listed above has not been verified by that flash.
- After reboot, Bluetooth required the existing per-device address provisioning overlay. Reading the phone's own persist `bdaddr.txt` read-only and applying `btmgmt public-addr` made hci0 `UP RUNNING`, BlueZ `Powered: yes`, and a short discovery produced 18 device events.

The public-fork includes `scripts/install-bluetooth-address-provisioning.sh`, the Bluetooth address service, and module loading for both indicator drivers. On a fresh reboot with the updated overlay installed, the address service finished successfully in approximately two seconds, hci0 was `UP RUNNING`, BlueZ reported `Powered: yes`, and discovery found nearby devices. On this BlueZ build `btmgmt` hangs with `/dev/null` as standard input; the script provides an empty pipe for noninteractive commands. The indicator modules also loaded on reboot.

The earlier verification record is [`verification-public-fork-20261221/README.md`](../../research/bullhead-charge-port/indicator/verification-public-fork-20261221/README.md). The red indicator was observed while charging; no other phone address was used.
