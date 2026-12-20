# Charging: read-only drivers and device-tree nodes

Status: Compiled and partially tested on device (three RAM boots with
read-only sampling). There is **no charging-control write path** anywhere
in this work.

## The five read-only drivers and their DT nodes

The five-patch read-only series (patch series dated 2026-12-20; all five
`git am` cleanly on the frozen baseline `35da69331` with rc=0) is mirrored in
the public fork as patches `0030`–`0034`. Public-fork `0034` is synchronized
with the corrected DT patch SHA
`dc7efeaac603a812560a3613d5b6ffe00ac00aefa4b33e5934d7ba5bb6019d9e`.

| Patch | Content | Offline build state |
|---|---|---|
| 0001 | PMI8994 charge-regs: 3 read-only register properties (built into the trim kernel image) | OOT recompile rc=0, `-Werror` clean |
| 0002 | PMI8994 FG (fuel gauge) read-only power_supply adapter | `.ko` rc=0, trim vermagic |
| 0003 | PMI8994 BCL `fg_user_adc` read-only sampling | `.ko` rc=0, trim vermagic |
| 0004 | SMB1358 read-only status checkpoint driver | `.ko` rc=0, trim vermagic |
| 0005 | DT nodes: BCL and VADC (batt_therm + reference channels) under `pmic@2`, SMB1358 `smb1358-status@1c` + QUP6 FIFO handling, FG `fg@4000` | rev-10/rev-101 DTC rc=0 |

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
   battery in the system; cross-checked raw SOC `soc_raw=0xea` → 92.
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
   (14→GND, 15→VDD). Vendor BTM-curve conversion of batt_therm gave
   V≈704 mV, T≈37.8 °C (INTERPOLATED branch). BCL raw reads varied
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
without a proven probe or register read. See
[`research/bullhead-charge-port/device-validation-20261220/DEVICE-RESULT.md`](../../research/bullhead-charge-port/device-validation-20261220/DEVICE-RESULT.md)
for the full boundary.

The public-fork `-base` image still needs a fresh build and normal-system bind
check before this corrected DT series can be called accepted for the baseline.

## Known boundaries (read before trusting any number)

- **BCL is not calibrated.** Only raw bytes 0x4254..0x4257 were read;
  calibration registers 0x4260–0x4265 were never read, so current
  direction, zero point, and net-current semantics are unverified. BCL
  values must not be used as `current_now` or for charging decisions.
- **VADC reads trigger ADC-control writes.** Probe and every raw read write
  ACCESS/EN_CTL1/CH_SEL/CONV_REQ. This is pre-existing upstream driver
  behavior, not introduced by the series — "read-only" refers to the
  device configuration, not to zero register writes.
- **No write path exists**: no charging-control, parallel-charge
  coordination, MEMIF transfer, or OTG arbitration is implemented, and no
  charging registers are written by these drivers.
- **Temperature is not independently verified**: the ≈37.8 °C figure comes
  from the vendor BTM curve applied to batt_therm codes and was never
  cross-checked against an independent thermometer (the pre-agreed
  falsification criterion: a measured (V,T) point off the curve's
  interpolation by more than ±50 mV would refute the curve).
- User-space presentation (UPower), state transitions on charge/discharge,
  and FG/SMB register read-back regressions were not verified.
