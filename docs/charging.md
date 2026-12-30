# Charging: read-only drivers and device-tree nodes

Status: Compiled and partially tested on device (three RAM boots with
read-only sampling). The FG STATUS path and UPower presentation were later
verified on the public-fork `-base` persistent Debian boot. The patches
mirrored in this public fork and the deployed product path have **no
main-charge CMD_CHG bit1 write path**; the only main-charge CMD_CHG bit1
writes documented here are the two one-off writes of the separate
2026-12-23 RAM-image experiment (not part of this fork, never flashed or
installed as the production boot image) described below.

## The four read-only drivers and one DT patch

The five-patch read-only series (patch series dated 2026-12-20; all five
`git am` cleanly on the frozen baseline `35da69331` with rc=0) is mirrored in
the public fork as patches `0030`–`0034`. The current public-fork `0034`
has SHA-256 `d274b0457f69bc8e67b643ecd4c3d6cea2b602b8d2c35ed01c3bbb571b90a5d6`.
Its SID2 VADC EOC interrupt uses `IRQ_TYPE_EDGE_RISING`; the earlier
level-low declaration caused an interrupt storm. The corrected DT was
deployed and tested on the rev-10 device, with one interrupt per sampled
conversion. This does not establish long-term stability.

| Patch | Content | Offline build state |
|---|---|---|
| 0001 | PMI8994 charge-regs: 3 read-only register properties (built into the trim kernel image) | OOT recompile rc=0, `-Werror` clean |
| 0002 | PMI8994 FG (fuel gauge) read-only power_supply adapter | `.ko` rc=0, trim vermagic |
| 0003 | PMI8994 BCL `fg_user_adc` read-only sampling | `.ko` rc=0, trim vermagic |
| 0004 | SMB1358 read-only status checkpoint driver | `.ko` rc=0, trim vermagic |
| 0005 | DT patch: BCL and VADC (batt_therm + reference channels) under `pmic@2`, SMB1358 `smb1358-status@1c` + QUP6 FIFO handling, FG `fg@4000` | rev-10/rev-101 DTC rc=0 |

Node placement: the three PMI nodes are direct children of `pmic@2` in
`pmi8994.dtsi`; SMB1358 and the QUP6 extension live in the Bullhead board
dtsi; the QUP6 `dmas`/`dma-names` deletion is scoped to the Bullhead `&blsp1_i2c6`
overlay. Both board revisions inherit everything. The series implements **no MEMIF transport**, no OTG patches,
no FUSB301 driver, no main-charger control: four read-only drivers (regmap
reads / I2C reads) and pure node descriptions.

## Three measured boots (all `fastboot boot`, no flashing)

1. **charger-psy boot** (boot `6899adb5…`, merged-v7 kernel): FG module
   bound with a correct parent-topology check; registered the only system
   power_supply `pmi8994-fg`, `capacity=92` (stable across repeated reads);
   on-demand main-charger sampling read `usbin_rt=0x04` (USB present),
   `usbin_input=0x08`, `chgr_sts=0x05` (decodes as CHARGING); optional
   STATUS property mode gave `status=Charging`, `CAPACITY=92`, exactly one
   battery in that earlier boot; cross-checked raw SOC `soc_raw=0xea` → 92.
   Boundary: only the USB-present + charging state combination was
   observed; DC-only, FULL, holdoff, inhibit, overvoltage, and error
   branches were not exercised, and repeated identical reads do not prove
   reads are side-effect free.
2. **trim boot** (boot `45e97315…`, trim kernel
   `6.12.112-trim-g35da693311a4-dirty`): basic RAM boot, NCM/SSH up, FG DT
   node present, QUP6 I2C client visible (client existence does not prove
   the chip answered), D-class charge-regs read back `cmd_chg=0x02
   chgr_cfg2=0x12 otg_trim6=0x00` unchanged. Note: the persistent rootfs
   had no `/lib/modules` directory for the trim release; old-release
   modules are not a validation substitute.
3. **battery telemetry boot** (boot `518e7f86…`): VADC and BCL modules
   loaded. SID2 IIO device read: batt_therm `in_voltage48_raw` ≈ 31873–31880
   (small drift), reference channels pinned at the driver clamp limits
   (14→GND, 15→VDD). A tentative vendor BTM-curve calculation gave
   V≈704 mV and T≈37.8 °C, but its calibration and temperature have not
   been independently verified; this is not a reliable temperature.
   BCL raw reads varied
   (`vbat_raw` 115–117, `ibat_raw` −1..3); monitor enable state was not
   itself read back.

## DTB synthesis: fdtoverlay + FDT NOP for the dmas deletion

A load-bearing toolchain fact from this work: **`/delete-property/` does
not work in a standalone dtbo.** `dtc -@`/`-A` compiles a plugin overlay
where the target node's `dmas`/`dma-names` simply do not exist inside
`__overlay__`, so the delete directives are silently dropped, and libfdt's
`fdt_overlay_apply` only sets properties/adds nodes — a zero-length
property is kept as an empty property, not a deletion. An overlay built
this way looked applied but left QUP6's `dmas` intact.

The working route: apply the overlay to the base DTB with `fdtoverlay`,
then post-process the merged DTB deterministically — rewrite the two
property tokens (`dmas`, value 16 B; `dma-names`, 6 B) of the QUP6 node to
FDT `NOP` tokens, then decompile/recompile into a clean DTB. The result was
verified by decompilation: QUP6 `status = "okay"` with **no `dmas` and no
`dma-names`**, and the DTS diff against the pre-image was exactly the two
deleted lines. QUP6 then falls back to the i2c-qup nodma FIFO path, which
is sufficient for the SMB1358's 4-byte register reads.

## Corrected DT bind validation (2026-12-20)

The corrected series was boot-tested in two temporary RAM images with the old
`6.12.112-bullhead-learn-g35da693311a4-dirty` kernel. Both images showed the
expected BCL, FG, and SMB1358 driver binds and readable read-only attributes;
the SMB1358 client was `0-001c`. The evidence package did not record a complete
serial/board identity for each boot, so it does not independently prove an
`rev-101` physical board or the current `-base` kernel. It also records VADC
probe `-ETIMEDOUT` on both revisions, and the charge-register helper loaded
without a proven probe or register read. The full device boundary is retained
in the accompanying research evidence; this public fork does not include the
per-device log bundle.

The public-fork `-base` image has since passed a normal-system bind check;
the persistent FG STATUS/UPower integration is recorded in
`research/bullhead-charge-port/fg-status-upower-field-20261221.md`.

## One-off CMD_CHG bit1 experiment (2026-12-23, RAM image only)

On 2026-12-23, 15:33–16:02 +08:00, a single authorized experiment ran on
the rev-10 device from a dedicated `fastboot boot` RAM image
(experimental kernel `6.12.112-base-g9d625563a1e6`, rev-10 DT). That
image is **not** part of this public fork, was never flashed or
installed as the production boot image, and exists only as review-only
research evidence under
`research/bullhead-charge-port/s6-slot-20261223/`. Its one-shot
init enforced a ≥600 s pre-write observation window, a two-write budget,
and an automatic reboot afterwards. The experiment wrote `CMD_CHG`
(0x1242) bit1 exactly twice, once in each direction: bit1←0
(`value=0 rc=0 changed=1`) and bit1←1 (`value=1 rc=0 changed=1`). An
earlier attempt the same day (direct connection to a Mac USB-C port)
aborted at the USB layer with zero experiment writes.

Observed state — one device, one session: the report gives
`chgr_cfg2=0x12` for the first frame and A0's first frame. The
`sid2 protected path active` indicator appeared exactly once, no MEMIF
dmesg line was reported, and the first-frame capacity was 85.

- bit1←0: `cmd_chg` read 0x02→0x00 and `chgr_sts` moved 0x85 (FAST)→
  0x80 with phase 0; the 5/15/30/60 s samples each reported that state.
- bit1←1: `cmd_chg` read 0x02 again; `chgr_sts` read 0x83 at the first
  sample and 0x85 (FAST) 30 s later; no replug was needed.
- The report marked the 600 s / 108-frame pre-write window clean. The
  boot partition (`p37`) hash was unchanged before and after; the device
  returned to the production boot (`efafd879…`, `-base` kernel), where
  FAST charge status was reported again.

Verdict ceiling: **command + status effective** — the report verdict is
`command+status effective (NOT net-charge proof)`. In this single
experiment, where the first frame and A0's first frame reported CFG2=0x12, the
recorded status followed the CMD_CHG bit1 changes. This supports the hypothesis
that bit1 is active-high in CFG2[7:6]=00 command mode; the report does not
establish the CFG2 mode at either write. This is **not** a proof of net
charging control: capacity/BCL readings were excluded as criteria, the
STS bit0/phase bits may share a source with CMD (disclosed
in the design), the 60 s cancel window cannot exclude a later firmware
rewrite, temperature was not observable (VADC temperature assessment
NO-GO), and other CFG2 values, other masters (RPM/firmware), repeated
use, long-term behavior, and other devices are not covered. No productized
charging-control feature exists; any further charging-register write
needs its own authorization and design review.

A subsequent independent review found that the experimental script did not
compare or retain CFG2 across every sample and could reset its OTG bit0
baseline during A0. The reported values do not show that either fault
occurred on the device, but the old RAM image must not be run again. A new
experiment needs corrected checks, independent review, and authorization.

Session-harness note (not a charging claim): attempt #1, with the phone
connected directly to a Mac USB-C port, came up as `sink attached: host`
with VBUS on — the kernel's regular OTG path, not an experiment write —
which broke gadget enumeration and ended in the image's script-triggered
software reboot. In attempt #2, through a hub, the observed FUSB301 line
was `source attached: device`. A
RAM-image session must verify the CC role line before running. These are
connection-topology observations from the two attempts, not a general
claim about hub roles or hub charging behavior.

Raw evidence: `research/bullhead-charge-port/s6-slot-20261223/out-s6/`
(`RESULT.md`, `report.txt`, console log).

## Known boundaries (read before trusting any number)

- **BCL physical readings are not independently validated.** The current
  read-only driver reads the device calibration bytes and applies the vendor
  conversion to its raw samples. This does not establish accuracy, zero
  point, sample freshness, or the direction of net battery current. Its
  values must not be used as `current_now` or for charging decisions.
- **VADC reads trigger ADC-control writes.** Probe and every raw read write
  ACCESS/EN_CTL1/CH_SEL/CONV_REQ. This is pre-existing upstream driver
  behavior, not introduced by the series — "read-only" refers to the
  device configuration, not to zero register writes.
- **No write path exists**: no charging-control, parallel-charge
  coordination, MEMIF transfer, or OTG arbitration is implemented, and no
  charging registers are written by these drivers. (The one-off
  2026-12-23 RAM-image experiment above is separate and is not part of
  this fork.)
- **Temperature is not independently verified**: the ≈37.8 °C figure comes
  from the vendor BTM curve applied to batt_therm codes and was never
  cross-checked against an independent thermometer (the pre-agreed
  falsification criterion: a measured (V,T) point off the curve's
  interpolation by more than ±50 mV would refute the curve). The vendor
  table also has a suspicious 65–66 °C discontinuity. Current SID2
  batt_therm is a raw-only `IIO_VOLTAGE` channel; do not use this estimate
  for charging protection. In this kernel, `iio_read_channel_processed()`
  can return a raw code successfully when the channel lacks processed and
  scale attributes. A temperature consumer must verify the channel type and
  actual processed-temperature support instead of treating a successful
  return as a temperature. Exposing a battery temperature property can cause
  automatic reads and conversions; adding an `io-channels` dependency also
  requires checking `fw_devlink` probe ordering so that the existing FG
  capacity and status provider remains available.
- UPower presentation is verified for the startup charging state: the
  status-only charger provider is `POWER_SUPPLY_TYPE_UNKNOWN`, UPower exports
  only `battery_pmi8994_fg`, and DisplayDevice matches FG capacity. FG has no
  independent poll/IRQ notification guarantee, so arbitrary later
  charge/discharge transition freshness remains unverified.
- SMB1358 read-only DT bind and four register attributes were also verified on
  the fresh `-base` boot (`cfg_14=0xd2`, `version1=0x20`, `cmd_chg=0x02`,
  `status_4=0x80`). These values do not prove physical charging, a write
  backend, or parallel-charge coordination.
