# Validation records for the Debian reference configuration

Status: Tested in an isolated ARM64 user space (proot + qemu); nothing here
was run on a phone.

## Static configuration install

Environment: Debian ARM64 user land executed with `proot` + `qemu-aarch64`
on a separate Linux host, starting from an archived early trixie arm64
rootfs (tar.zst SHA-256
`25a01ef4593a16f4b1a4cacf5940340829771da882ee68d685de284d90fc0003`). That
copy was not a fresh debootstrap output; the firmware-package diversion test
below had already been run in it.

- The five manually installed overlay files did not exist before the test.
  Afterwards three key permissions were verified from the host side: NCM
  gadget `root:root 0755`, service unit `root:root 0644`, wpa template
  `root:root 0600`.
- `systemctl --root=/ enable systemd-networkd.service nexus-usb-ncm.service
  ssh.service` returned 0, and the three expected links were found under
  the copy's `multi-user.target.wants`. The Wi‑Fi STA instance was not
  enabled.
- In this environment ARM64 `stat` failed to resolve files under proot, so
  file existence and permissions were confirmed from the host side; install
  checks are host-side verifications. `systemctl` complained that `/proc`
  was not mounted: the links were created, but this is not a full systemd
  boot and does not prove the network services work.
- Not done in this test: apt installation of the base packages, network
  testing, device boot, or any phone interaction. The full documented flow
  still needs a fresh Debian rootfs and a properly isolated environment.

## dpkg firmware diversion (isolated Debian ARM64 measurement)

- Base: the same archived early Debian trixie arm64 rootfs as above (tar.zst
  SHA-256 `25a01ef4…`). Not a fresh debootstrap output; it already had some
  base software.
- Environment: temporary copy on a separate Linux host, target ARM64 user
  land run through `proot -0 -q /usr/bin/qemu-aarch64`; no phone involved.
  This is a test of dpkg mechanics, not a boot or radio test.
- Firmware input: Debian `firmware-atheros` 20250410-2, package SHA-256
  `8387a45e9307052858185620ab30efebbf9660b072d6c8309673bf112e291f35`. The
  control archive contains only `control` and `md5sums` — no maintainer
  scripts.
- Test: created local, no-rename diversions for
  `/usr/lib/firmware/ath10k/QCA6174/hw3.0/board.bin` and `board-2.bin`
  (targets `board.bin.distrib`, `board-2.bin.distrib`), wrote an 8124-byte
  all-zero synthetic file at the standard `board.bin` path, then ran
  `dpkg -i` of the same official package twice against the same rootfs.
- Result: after both installs the synthetic file's SHA-256 was unchanged
  and the standard `board-2.bin` path did not exist. The two `.distrib`
  SHA-256 values were
  `1a8d225818b46986fc4f615594fbe448fa820618590d6902c8f844bb37cda667` and
  `66e83dde1c9af535df1fcd17c72971a96a263357300e921b358d35a353227d60`; the
  installed `firmware-6.bin` SHA-256 was
  `04d3bad5efa3f9fbe3ba53fd3e25fa9b0585ed227eea8111303b4e08861f979d`; the
  package status read `install ok installed 20250410-2`.
- Limits: the all-zero board file is only for overwrite testing and **must
  never be used on real wireless hardware**. Only divert-then-install in a
  new rootfs and reinstalling the identical package were tested. Migration
  with pre-existing files, upgrades to other package versions, the tools'
  own real-world behavior, boot ordering, factory-data extraction, RF, and
  Bluetooth all need separate verification.
