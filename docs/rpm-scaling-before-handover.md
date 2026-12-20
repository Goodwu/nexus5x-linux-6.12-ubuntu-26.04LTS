# RPM: scaling before handover (H7)

Status: Tested on device — 30 directed RAM-boot observations; acceptance
criterion was defined by the device owner as those 30 runs. Not a
randomized comparison, not per-transaction ACK proof, not a long-term fix.

## What the one-line patch does

H7 adds a single line to the msm8992 clock driver:

```
drivers/clk/qcom/clk-smd-rpm.c, msm8992_clks[]:
.scaling_before_handover = true,
```

patch SHA-256 `5442b4c46eeb587486fb27b1eab9ceb4408da8894ee23284fe62aa451013eba1`.

Order semantics (corrected against the reference-kernel order comparison):
on the factory 8992 kernel the ARC scaling request happens **after** the
SMEM/RPM handoff; the upstream 6.12 driver matches that order. H7 **inverts
it** — the scaling request is issued before the handoff. Do not describe H7
as "factory-like"; it is deliberately the opposite order.

A clean build of this single change is recorded in the reproduction work
(`h7-clean-20261219/BUILD-RESULT.md`): `.config` byte-identical to the
baseline, `Image.gz` fully linked (GNU build ID
`28ecb64e5ae087c32a24ac80573f7c8854d9f229`), module-ABI cross-checks
(19/19 `.ko` `this_module` size 0x440, DWARF `sizeof(struct module)`
0x440 in the new vmlinux, matching the baseline). Two honest limits of that
build: full `modules` target did not pass (single-module modpost failed for
12 cross-module-dependent `.ko`), so build acceptance covers the kernel
image and ABI records only; and the clean image was never booted — the
on-device evidence below comes from the earlier H7 diagnostic-line image
(`c8ae104a…` RAM image, runtime build ID
`533699758bab9c0db48331a4b023075f9a29415b`).

## Device acceptance: 30/30 directed RAM reboots

- Same H7-v7 RAM image (SHA-256
  `c8ae104a5cbcf7c12292004502f2f07a446c15f0057afcb5ebb191e5248dba4d`)
  booted 30 times via `fastboot boot`; 30 sends and 30 `Booting` all OKAY,
  nothing flashed. The stock init mounts the shared userdata read-write, so
  "no disk writes" is not claimed.
- All 30 rounds passed the agreed RPM observation: distinct boot IDs per
  round, consistent before/during/after capture, runtime GNU build ID
  `53369975…` every time, and both `qcom-clk-smd-rpm` and `qcom_smd_rpm`
  drivers bound at sampling time. Independent re-review covered rounds 1–20
  and 21–30 separately.
- The 30 captured kernel logs contained no `-110`, no RPM/SMD timeout text,
  and no "scaling not enabled".

## What this does and does not prove

- The owner's acceptance criterion was explicitly "30 directed restarts
  without a clear RPM error". That is **not** per-transaction ACK
  verification (no ACK-level logging), **not** a randomized interleaved
  control trial, and **cannot be extrapolated** to estimate an effect size
  or to exclude failures outside the observation window. No long-term run,
  suspend/resume, cold power-on, full functional pass, or hard-hang
  automatic recovery was tested.
- Round 30 showed a separate PCIe problem: the log contains `Phy link never
  came up`, a read-only live snapshot found only the root port
  `0000:00:00.0` (no Wi‑Fi downstream device), and only `lo`/`usb0`
  network interfaces, while RPM clock and rpmsg drivers stayed bound.
  Whether H7 caused this, or whether it relates to SSH-readiness timing, is
  unknown. **PCIe is tracked as a separate issue and is not part of this
  acceptance.** Some other rounds also showed controller timeouts; do not
  call this a 30× full-function pass.

## Scope boundary: all msm8992 boards

The patch touches `msm8992_clks[]` in `clk-smd-rpm.c`, which is common
msm8992 code, not a Bullhead-only DT property. On any msm8992 board the
same inversion (scaling request issued before the RPM handoff) is in
effect. Its effect on boards with a different RPM/SMEM firmware or use
profile is untested; the 30-round evidence covers exactly one Nexus 5X
(bullhead) and one RAM-boot kernel lineage.
