# Baseline offline build result

Status: **compiled successfully; not booted on a device**.

Date: 2026-12-20 (Asia/Shanghai)

## Inputs

- Kernel source: `linux-6.12.112.tar.xz` from kernel.org, SHA-256
  `164dc9d1f6c93c61a15e1f071c48379b467f2b17c469cce7223471968208ed03`;
  `scripts/fetch-sources.sh` now verifies this checksum before unpacking.
- Kernel tree after `prepare-kernel.sh`: Linux 6.12.112 plus patches 0001–0038 and the tracked Bullhead DTS layer.
- Final configuration: [`baseline.config`](baseline.config), SHA-256 `24a512254678f747670229ba2a4a9a5526d804fc369052f617ec916966e77273`.
- Configuration intent fragment: [`fragment-baseline.config`](fragment-baseline.config), SHA-256 `961744244f82979be29109621c1590ce27b327263a725bc875a4a9a8f4822cb7`.
- `olddefconfig` is idempotent: applying it to `baseline.config` produced the same SHA byte for byte.

## Build result

The build ran in an isolated OMV directory. Commands were equivalent to:

```text
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O=out Image.gz
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O=out modules
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O=out INSTALL_MOD_PATH=modules INSTALL_MOD_STRIP=1 modules_install
depmod -b modules 6.12.112-base-ga309a048a646
```

- Image.gz: exit `0`, SHA-256 `cb71d2a6cfc062d56fce69efa7d8c0e1010f069420f04b489ba98a55572da0cc`, size 9,228,492 bytes.
- Modules: exit `0`.
- Kernel release: `6.12.112-base-ga309a048a646`.
- Module count: 422 `.ko` files after the charging modules were enabled as `=m`.
- `Module.symvers` and depmod metadata were generated in the OMV output.

Verified module outputs include:

```text
asix.ko                         ax88796b.ko
nf_tables.ko                    nft_chain_nat.ko
nft_nat.ko                      nft_masq.ko
nft_compat.ko                   nft_log.ko
nft_limit.ko                    nft_reject.ko
nft_reject_inet.ko              nft_reject_ipv4.ko
nft_reject_ipv6.ko              hidp.ko
ath10k_pci.ko                   pmi8994_fg_psy.ko
pmi8994_bcl_readonly.ko        smb1358-ro-status.ko
```

`uhid` and `pmi8994_charge_regs` are built in, so they correctly appear in
`modules.builtin` rather than as separate `.ko` files.

## Build-order issue handled by the script

The first clean `-j4` Image attempt exited `2` because the upstream MSM
Makefile lets `msm_gem_submit.o` include `adreno/adreno_gpu.h` without sharing
the `ADRENO_HEADERS` dependency. On a fresh output directory this can race
`GENHDR`, producing `adreno_common.xml.h: No such file or directory`. The
source tree was not changed. `scripts/build-kernel.sh` now runs the same
`gen_header.py --no-validate` command used by the Makefile for all 20 generated
XML headers before starting the parallel Image build. The rerun compiled
`msm_gem_submit.o` and the Adreno objects, then Image.gz and all modules exited
zero.

## Scope of the evidence

This proves patch application, Kconfig resolution, Image.gz linking, full
module compilation, module installation and the requested nft/ASIX/charging
module closure. It does not prove that the combined image boots, that the
combined DTS behaves on Bullhead, or that Bluetooth, Wi-Fi, USB NIC, nftables
and charging work together. The individual device observations cited by the
repository docs came from earlier kernel combinations.

The original offline run stopped at kernel/Image/modules; it did not execute
`build-initramfs.sh` or `build-bootimg.sh`. A later field attempt therefore
used a historical `research/` ramdisk and exposed a source-mixing error during
handoff. Commits `5d186e3` and `30696b8` add the single-source
`build-baseline.sh` pipeline and provenance checks. Future boot artifacts must
come from that pipeline; the original Image.gz/module result above is compile
material, not a validated combined boot image.
