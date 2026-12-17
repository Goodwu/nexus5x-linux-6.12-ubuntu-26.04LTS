# Local kernel patches and their status

This directory collects the local source patches developed for the bullhead
Debian port: three Linux USB patches, one LK2nd USB patch, and a two-part RTC
patch series. The patch files are reproduced verbatim from the working
records; `SHA256SUMS` pins their exact bytes. Nothing in this repository
applies them automatically — see "Not wired into the build" below.

All identifiers below are SHA-256 unless stated otherwise.

## 1. Linux USB patches (apply in this order)

Target tree: Linux 6.12.112 bullhead kernel work, HEAD
`35da693311a4ef70d013bbfeedced64e7e297ca0`. The **preimages are verified per
file, not by tree cleanliness**: the source tree that produced these patches
was *not* a clean checkout (it carried an unrelated tracked DRM diff and
untracked bullhead DTS files). Before applying, check the per-file preimage
hashes, then run `git apply --check` and `git apply` from the kernel source
root, in order. These three file hashes do not identify the whole tree.

| # | File | Patch SHA-256 | Purpose |
| --- | --- | --- | --- |
| 1 | [`linux/bullhead-dwc3-qscratch-bit12-bit13.patch`](linux/bullhead-dwc3-qscratch-bit12-bit13.patch) | `4d0cffc4945b3a061be266d3a9ebfb4596dd3882bcc4bebb3c500684ded34c86` | VBUS override: on Bullhead (`lg,bullhead` machine + `qcom,msm8994-dwc3` wrapper), enable also sets QSCRATCH `+0xec[12]` and `+0x10[13]` alongside the stock `+0x10[20,28]`; disable clears `+0x10[13,20,28]` and leaves `+0xec[12]` untouched. Single file: `drivers/usb/dwc3/dwc3-qcom.c`. |
| 2 | [`linux/bullhead-dwc3-tcsr-mux.patch`](linux/bullhead-dwc3-tcsr-mux.patch) | `f5681706872782316b41f7441b1d267ddc52a69b6995c96e972e730a921cc0f1` | USB2 PHY mux: binding + DTS expose a second 4-byte `reg` (`reg-names "tcsr"`, window `0xfd4ab000/0x4`) on the wrapper, and the driver ORs bit 0 of it after the four clocks are up (read-back verified, `-EIO` if the bit stays clear). Only `of_machine_is_compatible("lg,bullhead")` + wrapper compatible `qcom,msm8994-dwc3` triggers this; the address itself is not hardcoded. Three files. |
| 3 | [`linux/bullhead-dwc3-tcsr-mux-observe.patch`](linux/bullhead-dwc3-tcsr-mux-observe.patch) | `f04da902bedf585b64f753be4f5600e1f22ac904e2465ce6beb8eb35e3eb4aca` | Optional instrumentation increment: logs each mux read/write/read value triple so the `0→1→1` sequence can be observed from the kernel log. Applies **only on top of patches 1 + 2**; do not apply to the clean driver alone. |

Exact preimage hashes (checked before applying, in the order above):

| Path (relative to kernel source root) | Preimage SHA-256 |
| --- | --- |
| `drivers/usb/dwc3/dwc3-qcom.c` | `9b64e102387ccc6c39cd9c3658199b38c413c0907d641ea36e39b8483aef864e` |
| `Documentation/devicetree/bindings/usb/qcom,dwc3.yaml` | `a60c0f0f781b3caa45b3176ae9980d8241014cea780e50141fb11eb6b3fef61e` |
| `arch/arm64/boot/dts/qcom/bullhead-usb.dtsi` | `0115cd0a802d56914567d18811d45471d7234ef01af11ab4d3277e930a61d47f` |

Intermediate results: after patches 1 + 2 the driver hashes to
`1ec2d154…`; after adding the observation patch it is `d5f4e20b…`. Do **not**
use the older driver snapshot `4a29d296…` as a baseline — it contains an
unrelated, inactive 20 ms reset experiment from an earlier diagnostic
lineage.

All three preimages are byte-identical to the corresponding files of public
`gregkh/linux` v6.12.112, so they can be re-derived from the vanilla tag.

## 2. LK2nd USB patch (historical; not applicable to the published branch)

File: [`lk2nd/bullhead-remove-usb-mux-write.patch`](lk2nd/bullhead-remove-usb-mux-write.patch)
— SHA-256
`953477b71341da27e2fdcec4f1ef33ba5389321722a8d809c01a1c49cf29917f`.

This patch removes the earlier LK-side write to the Bullhead USB2 PHY mux
(`0xfd4ab000` bit 0) that happened just before handing control to Linux,
leaving mux routing entirely to the Linux driver (patch 2 above). It touches
exactly four files (`app/aboot/aboot.c`, `app/aboot/boot.h`,
`platform/msm_shared/dev_tree.c`,
`platform/msm_shared/include/dev_tree.h`) and preserves the boot menu,
Android path, and fallback behavior.

**Important: this patch cannot be applied to the published fork.** It was
generated against a private build working tree ("b575") that sat on lk2nd
upstream commit `6e9100b61dce17a29681e0fd8f5b0a09def47c8a` plus local staged
and unstaged content — the HEAD alone is not the full base. Its four-file
preimages are:

| Path | Preimage SHA-256 |
| --- | --- |
| `app/aboot/aboot.c` | `1654f4ff9bca57b939255c2a3dc54fe181cca816e7e9aafcd79e0f030cb42037` |
| `app/aboot/boot.h` | `1c5ee426f7f47812e155ea8b69ecf72c12b64eafd11a93865d35cc813bd6a1d6` |
| `platform/msm_shared/dev_tree.c` | `bfd93a2e27c51db9d1266aaae4de3549a99c8336e993378e7f200eb29daac4f7` |
| `platform/msm_shared/include/dev_tree.h` | `9c7876cbdf3683a8023a1035e0fc37feffa1ab08e325917b7e4c648bfffce0bc` |

The behavior this patch creates (no LK mux write; Linux owns the mux) is what
the published [`Goodwu/lk2nd`](https://github.com/Goodwu/lk2nd)
`bullhead-dualboot` branch (based on the same upstream commit) documents for
the target: its dual-boot documentation states that lk2nd does not touch the
USB PHY mux there. Do not apply this historical patch
there; it is kept only as the verbatim source record of the tested build and
for reference against other working trees. In all cases verify with
`git apply --check` against the actual tree rather than assuming
applicability from a HEAD commit.

## 3. RTC persistence series (apply with `git am`, in order)

Baseline: Linux 6.12.112 bullhead tree, HEAD
`35da693311a4ef70d013bbfeedced64e7e297ca0` — the same baseline as the USB
patches. The series changes **five files** and contains **no device tree
changes**; verified candidate DTBs are byte-identical to the baseline, which
already has the RTC node. As with the USB patches the source tree was not
fully clean, so confirm these five paths match the baseline and keep any
other local modifications.

| # | File | Patch SHA-256 | Contents |
| --- | --- | --- | --- |
| 1 | [`rtc/0001-rtc-add-Bullhead-RTC-offset-persistence-backend.patch`](rtc/0001-rtc-add-Bullhead-RTC-offset-persistence-backend.patch) | `71769c82dbd5da4ad8734605f19deae6af5d1c2bb6abb4675ef5f7889456b170` | Persistence backend (`drivers/rtc/bullhead-rtc-persist.c`, `include/linux/bullhead_rtc_persist.h`). Not wired up by itself; applied first so part 2 can enable the full feature in one step. |
| 2 | [`rtc/0002-rtc-pm8xxx-add-Bullhead-read-only-PMIC-RTC-with-kern.patch`](rtc/0002-rtc-pm8xxx-add-Bullhead-read-only-PMIC-RTC-with-kern.patch) | `fc2cc259a6f990e73c19bab8088fa4cdb314d4d3df678c20dece5cdb30609b35` | Wires the backend into the PM8xxx RTC driver plus the frozen `Kconfig`/`Makefile` fragments (3 files, +264/−15). |

Apply from the kernel source root:

```sh
git rev-parse HEAD   # expect 35da693311a4ef70d013bbfeedced64e7e297ca0
git am /path/to/local-patches/rtc/0001-*.patch \
       /path/to/local-patches/rtc/0002-*.patch
```

(Commit author `Bullhead RTC contributors <bullhead-rtc@localhost>` is an
archival placeholder; the patches carry no fabricated `Signed-off-by`. If
submitting upstream, re-derive authorship and sign-offs properly.)

Required configuration:

- `CONFIG_RTC_DRV_PM8XXX=y` and `CONFIG_RTC_DRV_PM8XXX_BULLHEAD_PERSIST=y`
  (the latter depends on `OF` and `BLOCK` and selects the backend and
  `CRC32`).
- `CONFIG_RTC_BULLHEAD_PERSIST_FS_UUID` must be set to the UUID of the ext4
  filesystem holding the root, verified on the target device. An empty or
  wrong value makes every xattr access fail. The historical device's UUID is
  **not** a generic default — each device must supply its own.
- Disable `CONFIG_RTC_HCTOSYS`, `CONFIG_RTC_SYSTOHC`, and
  `CONFIG_RTC_INTF_DEV_UIE_EMUL`. The first version does not set the system
  wall clock at boot, and disabling HCTOSYS also disables suspend-time
  clock compensation.

xattr semantics: on this path the PMIC RTC is **read-only** (raw counter
reads only — no register writes, no alarms/IRQs). A standard RTC set-time
stores an offset (target UTC minus raw seconds) as the 40-byte little-endian
xattr `trusted.bullhead_rtc_v1` on the verified PID-1 real root `/linux`
(magic `BHRTOFF\0`, version 1, length 40, source 1, LE64 signed raw anchor +
UTC offset, reserved zero, CRC32C over the first 36 bytes). No user-space
RTC daemon is needed; the write is published only after the full record and
directory fsync and a re-check that the root is still the trusted one.
Before the root is ready, reads return `-ENODATA` and set-time returns
`-EAGAIN`. If a modification finishes with uncertain outcome (write result,
sync, or root identity), the boot enters a `FROZEN` state: reads/writes
return `-EUCLEAN` until reboot. A raw-counter rollback/wraparound latches
calibration as invalid. The checksum does not protect against a privileged
forger.

## 4. Test status and limitations

**USB combination (Linux patches 1–3 + the LK removal patch):** the field
evidence comes from one instrumented combination on one device: 20/20
consecutive soft-reboot boots through the LK2nd dual-boot menu (path A) and
20/20 through direct boot of the Linux image from the physical `boot`
partition (path B), each with a fresh boot UUID, USB NCM networking, SSH, a
matching kernel identity, and the mux observed as `pre=0 write=1 post=1`
from CPU reads. These were **instrumented builds**; the observation patch
logs CPU register values and does not prove the physical line switched.
- RPM/SMD `-110` timeouts appeared sporadically in a minority of boots
  (rounds A19 and B5/6/7/13/14/18/19) yet those USB trials still passed;
  the RPM issue itself is **unresolved** and unrelated to these patches.
- **Not verified:** VBUS-off behavior (the device tree has no extcon for
  this wrapper, so the disable path is unreachable in the tested
  configuration and probe enables the override unconditionally), host/OTG
  mode, role-switch or disconnect/reconnect lifecycle, cold power-on,
  long-term stability, and an actual Android boot after the tests. Treat the
  patches as reproducing the tested device-mode bit changes, not as a
  host-safe or lifecycle-complete fix.

**RTC series:** verified with a real `hwclock` write and read-back (UTC
round-trip within ~1 s of the host), persistence across a normal
shutdown/power-on, coexistence with Android boot in between, and recovery
checks. **Not tested:** automatic boot-time clock setting (HCTOSYS is off by
design), abnormal power loss, suspend/resume, long-term drift, and LSM
policy interactions with `trusted.*` xattrs.

## 5. Not wired into the build

The presence of these files does **not** mean the repository's build scripts
apply them. The inherited scripts build the upstream RAM-boot image and apply
only the separate top-level `patches/*.patch` set (upstream display/SMP work);
they never reference `local-patches/`. To use the patches documented here you
must apply them manually to a kernel or LK source tree as described above,
after checking the preimage hashes. Whether a rebuilt image matches the
field-tested binaries byte for byte depends on toolchain, timestamps, and
build paths, and is not claimed here.
