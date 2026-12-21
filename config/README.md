# Baseline kernel configuration

| File | SHA-256 | What it is |
|---|---|---|
| [`baseline.config`](baseline.config) | `948a3139fcab3ddb5ceffbe066336b374de87aa3abae464cc182d3d7e14c0c3c` | The full `.config` `scripts/build-kernel.sh` builds with. A fixed point of `olddefconfig`, including `CHARGER_PMI8994_STATUS=m`. |
| [`fragment-baseline.config`](fragment-baseline.config) | `961744244f82979be29109621c1590ce27b327263a725bc875a4a9a8f4822cb7` | The 23 options added on top of the device-tested trim configuration; kept as documentation of intent. |

`CONFIG_LOCALVERSION="-base"`, so the release is `6.12.112-base-g<git-describe>`
and never collides with any release already present on a phone under
`/lib/modules/`.

## Status: built and booted (2026-12-21)

This configuration was built in full on 2026-12-20 (Image.gz and all
modules, `rc=0`, 422 `.ko`) and rebuilt on 2026-12-21 with patches
`0001`–`0039` applied and the `dts/` files in place (423 `.ko`, Image.gz
`7593f416…`, release `6.12.112-base-g307e1c475979`). `scripts/fetch-sources.sh`
pins and verifies the kernel.org `linux-6.12.112.tar.xz` source
(`164dc9d1…`). The 2026-12-21 build was RAM-booted and then flashed to the
reference device inside the 32 MiB LK2nd package; observed on the phone:
USB NCM/SSH, Wi‑Fi (ath10k, DHCP), the Bluetooth controller powering on with
the per-device address service and discovering devices, the read-only
charging modules loading, and the battery-full LED trigger. Not verified on
hardware with this build: suspend/resume, long-term stability, the ASIX USB
NIC path, nftables rules beyond the service starting, and the keyboard
path with the built-in `UHID`.

### Device-specific value: the RTC persist UUID

`CONFIG_RTC_BULLHEAD_PERSIST_FS_UUID` is the ext4 UUID of the reference
device's `userdata` filesystem (`57f8f4bc-abf4-655f-bf67-946fc0f9f25b`).
On a device whose userdata has a different UUID the RTC backend refuses to
load (fail-closed): no boot-time restore and no 11-minute NTP→RTC commits
happen there, and the rest of the system is unaffected. To use it on another
device, read that device's UUID (`tune2fs -l /dev/mmcblk1p45 | grep UUID`)
and set the option before building. A changed configuration is a new
baseline: `build-kernel.sh` refuses `olddefconfig` drift, the SHA in the
table above and the provenance files record the configuration that was
built, and the initramfs/boot image scripts compare against it.

## What it is made of

Start from the trim configuration that was boot-tested on 2026-12-19
(`67865df2…`, extracted from the running kernel's IKCONFIG; `Image.gz`
`cfc0c299…`). That build removed 322 `=m` options (most of netfilter, many
USB NIC drivers, several CPU governors) and added `CONFIG_PMI8994_CHARGE_REGS=y`.
The trim configuration alone is **not** sufficient for the baseline because it
also dropped things the baseline needs, so the fragment adds them back:

| Group | Options | Why |
|---|---|---|
| Bluetooth LE | `BT_LE=y`, `BT_LE_L2CAP_ECRED=y` | The QCA6174 keyboard is a BT5.0 LE HID device; the device-tested Bluetooth build used exactly these. `BT=m` stays. |
| HID over BT | `UHID=y` | The keyboard test loaded `uhid.ko` by hand; built in here. |
| USB NIC | `USB_USBNET=m`, `USB_NET_AX8817X=m`, `AX88796B_PHY=m` | The ASIX AX88772C adapter (`asix.ko`, `ax88796b.ko`). `USB_NET_AX8817X` is the 6.12.112 Kconfig name that produces `asix.ko`. `MII=m` and `PHYLIB=y` were already set. |
| Charging read-only drivers | `PMI8994_FG_PSY=m`, `PMI8994_BCL_READONLY=m`, `SMB1358_RO_STATUS=m`, `CHARGER_PMI8994_STATUS=m` | These read-only drivers are built from the tree so the module set is complete. `CHARGER_PMI8994_STATUS` also supplies the `battery` power_supply consumed by the charging LED triggers. `PMI8994_CHARGE_REGS=y` (built-in) was already in the trim configuration. |
| nftables (minimal) | `NF_TABLES=m`, `NF_TABLES_{INET,NETDEV,IPV4,IPV6,ARP}=y`, `NFT_{NAT,MASQ,COMPAT,LOG,LIMIT,REJECT,REJECT_INET}=m` | Enough for `nftables.service` to start and for basic NAT/filter rules. `NF_CONNTRACK=m`, `NF_NAT=m` and `NETFILTER_XTABLES=m` were already set. |

Kconfig names that differ from what one might expect on 6.12.112:
`NFT_CHAIN_NAT_IPV4`/`IPV6` do not exist (`NFT_NAT=m` yields
`nft_chain_nat.ko`); `NFT_COUNTER` does not exist (the counter expression is
inside `nf_tables.ko`); the `NF_TABLES_<family>` options are bool and must be
`=y`.

Everything else in `baseline.config` is the trim configuration unchanged,
including the RTC v7 options (`RTC_DRV_PM8XXX=y`,
`RTC_DRV_PM8XXX_BULLHEAD_PERSIST=y`, `RTC_DRV_PM8XXX_BULLHEAD_HCTOSYS=y`),
the USB NCM gadget (`USB_CONFIGFS=y`, `USB_F_NCM=y`), `EXT4_FS=y`, `MODULES=y`,
`CONFIG_MODVERSIONS` off, and the full `DRM_MSM` chain.

## Resulting module set (from the 2026-12-20 build)

422 `.ko` in total. Verified present: `asix.ko`, `ax88796b.ko`,
`nf_tables.ko`, `nft_chain_nat.ko`, `nft_nat.ko`, `nft_masq.ko`,
`nft_compat.ko`, `nft_log.ko`, `nft_limit.ko`, `nft_reject.ko`,
`nft_reject_inet.ko`, `nft_reject_ipv4.ko`, `nft_reject_ipv6.ko`, `hidp.ko`,
`ath10k_pci.ko`, `pmi8994_fg_psy.ko`, `pmi8994_bcl_readonly.ko`,
`smb1358-ro-status.ko`. Built in (no `.ko`): `uhid`, `pmi8994_charge_regs`.

Because `CONFIG_MODVERSIONS` is off, `/lib/modules/<release>/` on the phone
must come from this exact build; mixing it with modules from another release
will not load.

## Not covered by the build verification

- Nothing here proves the combination boots, or that Wi-Fi, Bluetooth, the
  USB NIC, nftables rules or the charging drivers work together on the device.
- The trim build never re-tested Wi-Fi, Bluetooth or USB peripherals after
  trimming; the Bluetooth and ASIX items come from separate device sessions
  on other kernel configurations.
- `nftables.service` failed with "Protocol not supported" on kernels that
  had `NF_TABLES` off. The configuration now provides the modules, but no
  ruleset has been loaded or tested.
- The corrected charging DT patch removes both QUP6 `dmas` and `dma-names` in
  the Bullhead overlay. Earlier device tests used synthesized DTBs; the
  current public-fork DTB still requires a fresh build and normal-system bind
  check before it can be treated as the same runtime combination (see
  `docs/charging.md`).

## Deterministic build inputs

`scripts/prepare-kernel.sh` fixes the author/committer dates for its generated
base and DTS commits, and the `git am` committer date for every local patch.
`scripts/build-kernel.sh` fixes `SOURCE_DATE_EPOCH`, the kernel build timestamp, the build user/host, and
`KBUILD_BUILD_VERSION=1`; it removes the generated `O=/.version` counter before
building. Together with the pinned patch bytes and full `baseline.config`, this
makes the generated release hash, build number and embedded build metadata
stable across repeated rebuilds of the same source inputs. The build script
refuses to continue if `olddefconfig` changes `baseline.config`, and
`prepare-kernel.sh` verifies the kernel source tarball before using it.

Use `scripts/build-baseline.sh` for a bootable artifact. It runs source fetch,
kernel, module installation, BusyBox, Debian handoff initramfs, and boot image
stages in order. Each stage writes provenance and later stages refuse to
consume a different source commit, configuration, release, Image.gz,
modules.dep, or firmware manifest. Historical ramdisks from `research/` are
not valid inputs for the baseline boot image.

Use `scripts/build-baseline.sh` for a bootable artifact. It runs the kernel,
module installation, initramfs, and boot image stages in order. Each stage
writes provenance and later stages refuse to consume a different source
commit, configuration, release, Image.gz, modules.dep, or firmware manifest.
The initramfs is therefore generated by this checkout's
`scripts/build-initramfs.sh`; historical ramdisks from `research/` are not
valid inputs for the baseline boot image.

## Build note: msm register header race

`drivers/gpu/drm/msm/Makefile` hangs the generated register headers only on
the `adreno-y` objects, but `msm_gem_submit.o` (in `msm-y`) also includes
`adreno/adreno_gpu.h`. With `-j`, `msm_gem_submit.o` can be scheduled before
`GENHDR` runs and the build dies with `adreno_common.xml.h: No such file or
directory`. Earlier builds did not hit it because their `generated/` directory
already existed from a previous run. `scripts/build-kernel.sh` therefore
generates the 20 headers first, with the same `gen_header.py --no-validate`
command line the Makefile uses. This is a build-order workaround, not a source
change; a proper fix belongs upstream (add `msm_gem_submit.o` to the dependency
line).
