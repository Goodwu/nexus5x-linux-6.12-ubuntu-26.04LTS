# Local patches 0026–0038

Patches `0001`–`0025` are inherited from the upstream project this fork is
based on (display, SMP, clocks, PCIe and other msm8992/msm8994 enablement
work; described in [`docs/upstream-README.md`](../docs/upstream-README.md)).
Patches `0026`–`0038` are this fork's own additions. `scripts/prepare-kernel.sh`
applies the whole series with `git am`, in numeric order:

1. Before applying any patch it copies the board device trees from `dts/`
   (`bullhead-*.dtsi` and the two `msm8992-lg-bullhead-rev-*-learn.dts`
   files) into the kernel tree at `arch/arm64/boot/dts/qcom/`, and records
   them as the commit `bullhead dts`. Several local patches modify files that
   live there (0034 and 0036), so the copy must happen before `git am`.
2. It then applies `patches/*.patch` (`0001`–`0038`) with `git am`,
   wrapping header-less patches (0035–0037, plain diffs) into a minimal
   mbox first.

`build-kernel.sh` therefore no longer copies `dts/*.dts*` after patching:
the patched copies already sit in the tree, and a re-copy would overwrite
the patched `bullhead-usb.dtsi` and silently undo patch 0036. The board
`dts/` directory remains the source of truth for those files; patch 0036 is
written against exactly the `dts/bullhead-usb.dtsi` copy.

Patch bytes are pinned in [`SHA256SUMS.local`](SHA256SUMS.local); verify with
`shasum -a 256 -c SHA256SUMS.local` from this directory.

## 0026–0029: Bullhead RTC offset persistence (v7)

Content: adds `drivers/rtc/bullhead-rtc-persist.c` and
`include/linux/bullhead_rtc_persist.h`, wires them into the PM8xxx RTC
driver and `drivers/rtc/Kconfig`/`Makefile`, restores the wall clock from
the persisted offset, and moves the boot-time set decision to PID 1
(`0004`). The PMIC RTC is read-only on this path; a standard RTC set-time
stores a signed offset as a `trusted.*` xattr on the verified PID-1 root,
and only a forward-moving candidate (>2 s ahead) is ever applied, at most
once per boot, through a root-only sysfs trigger (`/sys/class/rtc/rtc0/
hctosys_try`). A checksum does not protect against a privileged forger.

Status: deployed and field-verified on the reference device (v7 lineage,
two documented boots with the wall clock advanced from the persisted RTC
within ~1 s of the host, and the 30-reboot RPM observation run below used
an RTC v7 image). Applied as `git am` on the clean 6.12.112 + `0001`–`0025`
baseline without fuzz or rejects. Not verified: behaviour after a full
power loss that resets the PMIC RTC, suspend/resume wall-clock keeping,
long-term drift, and LSM policy interactions with `trusted.*` xattrs.

Notes: authorship is the archival placeholder
`Bullhead RTC contributors <bullhead-rtc@localhost>`; the patches carry no
`Signed-off-by` (intentional — re-derive before any upstream submission).
0004 has one known checkpatch error (`Missing Signed-off-by`) plus two
CHECK-level style notices; the source was not modified to satisfy the
checker. Requires configuration: `CONFIG_RTC_DRV_PM8XXX=y`,
`CONFIG_RTC_DRV_PM8XXX_BULLHEAD_PERSIST=y`,
`CONFIG_RTC_BULLHEAD_PERSIST_FS_UUID` set to the verified ext4 UUID of the
device root (`config/baseline.config` ships the reference device's value;
see `config/README.md` before building for another device).
`CONFIG_RTC_HCTOSYS` and `CONFIG_RTC_INTF_DEV_UIE_EMUL` are disabled;
`CONFIG_RTC_SYSTOHC=y` with `RTC_SYSTOHC_DEVICE="rtc0"` is **enabled**: once
NTP is synced, the kernel's 11-minute mode calls the RTC set-time path, which
commits a new offset record (xattr + fsync on the verified root) about every
11 minutes and never writes the PMIC. The PID-1 trigger is the initramfs
`rtcstage` helper in `debian/initramfs/rtcstage.c`, staged by
`debian/initramfs/init` and built by `scripts/build-initramfs.sh` (added
2026-12-21); boot images built from this fork before that date had no
automatic boot-time clock setting.

## 0030–0034: read-only charging/battery instrumentation

Content: four read-only drivers plus their DT nodes —

- 0030 `drivers/misc/pmi8994_charge_regs.c` (CONFIG_PMI8994_CHARGE_REGS):
  read-only PMI8994 charger register attributes, with probe-time topology
  checks (parent SPMI USID 2 / pmic@2 / PMI8994) and read-once semantics.
- 0031 `drivers/power/supply/pmi8994_fg_psy.c` (CONFIG_PMI8994_FG_PSY):
  read-only fuel-gauge adapter exposing CAPACITY from the SOC register.
- 0032 `drivers/power/supply/pmi8994_bcl_readonly.c`
  (CONFIG_PMI8994_BCL_READONLY): read-only BCL `fg_user_adc` sampling.
- 0033 `drivers/power/supply/smb1358-ro-status.c`
  (CONFIG_SMB1358_RO_STATUS): read-only SMB1358 status checkpoint driver,
  bound to the explicitly instantiated I2C client at QUP6 address 0x1c.
- 0034 DT nodes for the above: BCL/VADC/SMB1358/FG children under
  `pmi8994.dtsi`, the SMB1358 + QUP6 extension in
  `msm8992-lg-bullhead.dtsi`, and removal of QUP6 `dmas`/`dma-names` in the
  Bullhead `&blsp1_i2c6` overlay so that bus uses the i2c-qup FIFO (PIO)
  fallback, like the existing BLSP2 QUP5 bus used by FUSB301.
  The SID2 VADC EOC `interrupts` cell is `IRQ_TYPE_EDGE_RISING`, the
  upstream convention for every SPMI VADC node: the driver's ISR only
  signals a completion and depends on the edge-flow ack to clear the
  latched status. First deployed as `IRQ_TYPE_LEVEL_LOW` (2026-12-20/21),
  the latched EOC bit was never cleared and the IRQ re-fired at ~25k/s on
  CPU0 (a full core in hardirq), causing 150-400 ms RTT and packet loss on
  usb0 and wlp1s0; corrected 2026-12-22.

Status: the corrected DT series passed clean `git am`, rev-10/rev-101 DTC and
static compatible/QUP6 checks. A separate old `-learn` RAM-image evidence
package observed BCL, FG and SMB1358 bind/read results, but did not record
complete per-boot board identity and did not run the current public-fork
`-base` kernel. Known boundaries: BCL raw bytes are
not calibrated (no verified current direction/zero point, so they are not
a `current_now` source); the VADC battery-temperature conversion was not
cross-checked against an independent temperature source; VADC reads
trigger ADC control writes (upstream driver behaviour, not introduced
here); none of the drivers has a write path. The 0005 lineage places these
nodes in the untracked `-learn` dtsi overlay of the research image, while
this series puts them in the tracked shared dtsi files — the five research
nodes are attribute-identical in both placements, but the resulting DTB
differs from the device-verified research DTB in the learn-overlay content
(see "DTB lineage" below). None of this establishes charging control: it
is instrumentation only.

## 0039: PMI8994 charging indicator

- `0039-power-supply-pmi8994-status-and-led-provider.patch` adds the read-only
  PMI8994 `battery` power_supply provider used by the charging LED triggers.
- `dts/bullhead-learn.dtsi` enables the SID2 charger status node and the SID3
  PMI8994 LPG red/green indicator channels. Red uses `battery-charging`; green
  uses `battery-full`.
- This was initially an offline candidate; it was subsequently booted on the
  target Nexus 5X and loaded successfully. The actual battery state was
  `Charging`, with the red LED trigger at brightness 255 and the green LED at
  brightness 0. The Android channel mapping remains a board-level assumption.

## 0035–0037: Bullhead DWC3 USB fixes (VBUS override, USB2 PHY mux, logging)

Content, in strict application order (0037 is an increment on top of
0035 + 0036 and must not be applied to the clean driver alone):

- 0035: on the Bullhead machine with the `qcom,msm8994-dwc3` wrapper, the
  vbus override also sets QSCRATCH `+0xec[12]` and `+0x10[13]` alongside
  the stock bits (`drivers/usb/dwc3/dwc3-qcom.c` only).
- 0036: binding + `bullhead-usb.dtsi` expose a second 4-byte `reg`
  (`reg-names "tcsr"`, `0xfd4ab000/0x4`) on the wrapper, and the driver
  sets bit 0 of it after the four clocks are up, with an `-EIO` read-back
  check; only `lg,bullhead` + `qcom,msm8994-dwc3` is affected.
- 0037: optional instrumentation that logs each mux read/write/read value
  triple.

Status: the instrumented combination (0035–0037 plus a bootloader-side
change that is not part of this series) passed 20/20 consecutive soft
reboots through the LK2nd dual-boot menu and 20/20 direct boots, each with
USB NCM networking and SSH, and the mux observed as `pre=0 write=1
post=1` from CPU reads. These were instrumented builds; the logs prove the
register sequence, not the physical line state. Not verified: VBUS-off
behaviour (the disable path is unreachable in the tested configuration —
the device tree has no extcon for this wrapper and probe enables the
override unconditionally), host/OTG mode, role switch and
disconnect/reconnect lifecycle, cold power-on, and long-term stability.
Treat the patches as reproducing the tested device-mode bit changes, not
as a host-safe or lifecycle-complete fix.

Format note: 0035–0037 are plain `diff --git` files without mail headers
(0037 carries `index` lines). `git am` cannot auto-detect that format
(verified failing on git 2.56.1), so `prepare-kernel.sh` wraps header-less
patches into a minimal mbox — fixed placeholder author/date and a
filename-derived `Subject:` — before applying them. The patch bytes in
this directory stay verbatim; only the generated commit identity is
synthetic.

## 0038: RPM SMD clock scaling before handover (experimental "H7")

Adds one flag (`scaling_before_handover = true`) to the msm8992 clock
descriptor in `drivers/clk/qcom/clk-smd-rpm.c`. This affects all msm8992
devices, not just Bullhead. The reference Bullhead 3.10 kernel uses the
opposite ordering; this patch does not restore that ordering.

Status: the user accepted the RPM/SMD `-110` timeout issue as resolved
based on 30 RAM-reboot observations of an image carrying this change on
top of the RTC v7 baseline — each reached SSH, had a distinct boot ID and
matching kernel build, bound the RPM clock and rpmsg drivers, and showed
no `-110` in the captured kernel log. Those runs were not randomized or
interleaved, did not verify individual RPM ACKs, and do not rule out
failures outside the observed windows. Other functions were not uniformly
healthy in those runs: `nftables.service` failed in the initial boot (as
it had before the test), and the final reboot logged a PCIe PHY link
failure with no Wi-Fi initialization observed by capture time; later
Wi-Fi state and its cause are unknown (a separate comparison against the
vendor 3.10 kernel's CNSS/PCIe bring-up sequencing did not establish a
cause or a fix). Suspend/resume, DVFS and long-term behaviour remain
unverified.

## Bluetooth: DTS without a patch file

The Bluetooth DTS content lives in the `dts/` directory, not in this
series: `dts/bullhead-bluetooth.dtsi` plus one `#include` line in each of
the two `msm8992-lg-bullhead-rev-*-learn.dts` files, copied into the tree
by step 1 of `prepare-kernel.sh`. It exposes the existing BLSP2 UART2
four-wire route as `serial1`, enables the UART with `uart-has-rtscts`, and
adds a `qcom,qca6174-bt` serdev child with a PM8994 GPIO19 enable pin and
a local 32.768 kHz fixed-clock node. That clock is a software model only —
it satisfies the `hci_qca` clock API but does not establish that the
physical 32.768 kHz route or waveform to the module exists; the global
`sleep_clk` (32764 Hz), GPIO18 and the shared WLAN regulator are
unchanged.

Status: field-tested on the device via RAM boot (no partition written):
QCA6174 firmware patch/NVM download over UART completed, the controller
entered `powered`, LE and BR/EDR discovery each ran once, LE discovery
coexisted with Wi-Fi 5 GHz (28/28 gateway pings), and a Bluetooth 5.0
keyboard was paired and typed on. Not verified: long-term stability,
suspend/resume behaviour, automatic re-initialization across reboots, and
the physical clock route. The kernel configuration for Bluetooth (`CONFIG_BT_LE=y` etc.) is **not**
handled by patches — it is part of the full trim-derived baseline in
[`config/baseline.config`](../config/baseline.config), documented in
[`config/README.md`](../config/README.md), not this series.

## DTB lineage caveat

The device-verified DTBs from the December 2026 field work (RTC v7, USB
instrumentation, charging research) were built on a working tree that
carried the `bullhead-*` board files as *untracked* content, and the
tested charging image's DTB was synthesized from that tree with
`fdtoverlay` (including the QUP6 FIFO handling). A tree rebuilt by
`scripts/prepare-kernel.sh` tracks the same board files as regular files
instead, and `make dtbs` output therefore differs from the field-verified
DTBs in the learn-overlay content and in how the charging-image DTB was
composed. The patched-in research nodes (0034) are attribute-identical to
their field-verified counterparts, but byte-level DTB identity with the
field-tested images is neither claimed nor expected.

## Provenance and order dependencies

- 0026–0029 verbatim from `research/bullhead-rtc-xattr/v7-patch-series/`
  (`0001`–`0004`, only the filename prefix changed).
- 0030–0033 are verbatim from
  `research/bullhead-charge-port/patch-series-20261220/patches/`
  (`0001`–`0004`, only the filename prefix changed). 0034 is synchronized
  with the corrected `0005` DT patch; its SHA-256 is
  `dc7efeaac603a812560a3613d5b6ffe00ac00aefa4b33e5934d7ba5bb6019d9e`.
- 0035–0038 verbatim from the former `local-patches/linux/` directory.
- The historical `local-patches/` records — the LK2nd USB-mux patch (which
  cannot be applied to the published branch; it was generated against a
  private lk2nd working tree, and the published `bullhead-dualboot` branch
  already behaves as if it were applied) and the older two-patch RTC
  series — remain in the research archives they came from and are not
  carried here.

Within the series, real order dependencies are: 0026 → 0027 → 0028 → 0029
(RTC stack), 0035 → 0036 → 0037 (0037 modifies code introduced by 0036),
and 0030–0034 are self-contained relative to each other except that 0034
adds the DT nodes the 0030–0033 drivers bind to. The whole set applies
cleanly on top of `0001`–`0025` in numeric order; applying `0026`–`0038`
onto a tree that lacks `0001`–`0025` is not expected to work in general
(the trees overlap only in unrelated files, but that combination is
untested).
