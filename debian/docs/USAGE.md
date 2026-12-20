# Debian 13 base system reference configuration

Status: Tested on device — limited (see "Validation boundary"). The static
files and enable links below were verified on an isolated Debian ARM64 copy,
not on a phone.

This directory provides the Debian trixie arm64 base package list and the
USB NCM / Wi‑Fi STA reference configurations. They are a public rebuild
reference, **not** a byte-for-byte backup of the final files that lived on
the phone, and this overlay has not been deployed on the phone by this
workstream. Perform the steps below in a throwaway isolated environment.

## Preparation

Obtain a Debian 13 trixie arm64 root filesystem and make a single-use,
disposable copy. Boot the copy in an isolated container or VM and confirm
that the `/` used below is that copy, not the build host or the phone.
The isolated environment must not touch protected host files, disks, or
devices. **chroot and proot are not security boundaries**; package
maintainer scripts run with your privileges.

Expose this directory read-only to the isolated environment, for example as
`/inputs/nexus-debian`. Run every command inside that environment; never
apply them to the build host's `/etc` or `/usr`. The isolated environment
needs a working Debian trixie mirror (or a full offline package set you
supply); package versions are not pinned by this directory.

## Install the base packages

As root inside the isolated environment, verify the environment first, then
install the packages listed in [`base-packages.list`](../packages/base-packages.list):

```sh
id -u
cat /etc/debian_version
dpkg --print-architecture              # should print arm64
```

Confirm the first output is `0`, the system is Debian 13, and the
architecture is `arm64`; otherwise stop. Then:

```sh
apt-get update
apt-get install --no-install-recommends \
  systemd systemd-sysv udev dbus openssh-server wpasupplicant iw iproute2 \
  util-linux bluez firmware-atheros
dpkg --audit
```

On Debian trixie the networkd binary and service ship with the `systemd`
package; there is no separate `systemd-networkd` package. This step may
generate SSH host keys or other machine identity: when preparing a
replicable image, give every device its own keys and identity and never
publish or clone an existing private key.

## Install the reference configuration

Review the files under [`overlay/`](../overlay/) first. The example below
assumes `/inputs/nexus-debian` points at this directory inside the isolated
environment; it refuses to overwrite any of the listed files if they already
exist. On conflict, stop and compare manually instead of forcing an
overwrite. Run the whole block as one shell script; any error stops it:

```sh
set -eu
SRC=/inputs/nexus-debian
for rel in \
  usr/local/libexec/nexus-usb-ncm-gadget \
  usr/local/libexec/bullhead-bluetooth-address \
  usr/lib/systemd/system/nexus-usb-ncm.service \
  usr/lib/systemd/system/bullhead-bluetooth-address.service \
  etc/modules-load.d/bullhead-bluetooth.conf \
  etc/systemd/network/10-usb-ncm.network \
  etc/systemd/network/20-wlan-sta.network \
  etc/wpa_supplicant/wpa_supplicant-wlp1s0.conf
do
  test -f "$SRC/overlay/$rel"
  if test -e "/$rel" || test -L "/$rel"; then
    printf 'already exists, stopping: /%s\n' "$rel" >&2
    exit 1
  fi
done
link_rel=etc/systemd/system/multi-user.target.wants/bullhead-bluetooth-address.service
test -L "$SRC/overlay/$link_rel"
if test -e "/$link_rel" || test -L "/$link_rel"; then
  printf 'already exists, stopping: /%s\n' "$link_rel" >&2
  exit 1
fi
install -D -m 0755 "$SRC/overlay/usr/local/libexec/nexus-usb-ncm-gadget" /usr/local/libexec/nexus-usb-ncm-gadget
install -D -m 0755 "$SRC/overlay/usr/local/libexec/bullhead-bluetooth-address" /usr/local/libexec/bullhead-bluetooth-address
install -D -m 0644 "$SRC/overlay/usr/lib/systemd/system/nexus-usb-ncm.service" /usr/lib/systemd/system/nexus-usb-ncm.service
install -D -m 0644 "$SRC/overlay/usr/lib/systemd/system/bullhead-bluetooth-address.service" /usr/lib/systemd/system/bullhead-bluetooth-address.service
install -D -m 0644 "$SRC/overlay/etc/modules-load.d/bullhead-bluetooth.conf" /etc/modules-load.d/bullhead-bluetooth.conf
install -D -m 0644 "$SRC/overlay/etc/systemd/network/10-usb-ncm.network" /etc/systemd/network/10-usb-ncm.network
install -D -m 0644 "$SRC/overlay/etc/systemd/network/20-wlan-sta.network" /etc/systemd/network/20-wlan-sta.network
install -D -m 0600 "$SRC/overlay/etc/wpa_supplicant/wpa_supplicant-wlp1s0.conf" /etc/wpa_supplicant/wpa_supplicant-wlp1s0.conf
install -d -m 0755 /etc/systemd/system/multi-user.target.wants
ln -s /usr/lib/systemd/system/bullhead-bluetooth-address.service "/$link_rel"
```

The overlay enables the Bluetooth address service in the reference rootfs. The
service reads exactly one `bdaddr.txt` from a read-only `persist` mount and
never stores the address in the image. If the controller loses the address on
reboot, the same address is applied again; no evidence shows repeated writes
are harmful. Create `/etc/bullhead-bluetooth/address-provisioning.disable` and
disable the unit to stop provisioning. The three USB NCM files match the rebuild
documentation in the repository root ([`debian/README.md`](../README.md)):
the gadget uses a fixed local USB MAC, `172.16.42.1/24`, and single-address
DHCP; check for address conflicts before connecting several devices at once.

## Enabling and user credentials

Still inside the isolated environment, enable networking, NCM, and SSH.
`systemctl --root=/ enable` only creates boot symlinks in the target root;
it does not start services. This is build configuration and not proof of a
phone boot:

```sh
systemctl --root=/ enable systemd-networkd.service nexus-usb-ncm.service ssh.service
```

The Wi‑Fi template contains only commented-out network placeholders and
connects to nothing by default. Fill in your own network configuration in
the target's `/etc/wpa_supplicant/wpa_supplicant-wlp1s0.conf` and keep the
file mode `0600`; never commit or package credentials into public
artifacts. After confirming the interface really is `wlp1s0` and the
configuration is complete, explicitly run in the target environment:

```sh
systemctl --root=/ enable wpa_supplicant@wlp1s0.service
```

Set up your own login account and SSH public key. This directory ships no
password, public key, passwordless sudo, or automatic-login configuration.
Wi‑Fi firmware, per-device board data, and the Bluetooth user space are
covered in [`ROOTFS.md`](ROOTFS.md). Kernel, boot image, and rootfs handoff
are separate build steps.

## Validation boundary

- USB NCM, SSH, and Wi‑Fi ran on the historical system in specific boots,
  but the configuration here is a rebuild reference and has not been
  validated by installing it on the phone.
- The five static file installs and the three service enable links were
  verified on an early Debian ARM64 copy; see
  [`VALIDATION.md`](VALIDATION.md). The full package install and overlay
  procedure has not been exercised end to end on a fresh debootstrap rootfs;
  package versions, dependencies, image creation, and first boot still need
  validation.
- Package sources and dependencies are not pinned to a snapshot; no
  byte-identical match with the historical system is claimed. The overlay
  contains no per-device wireless board data, Bluetooth address, pairing
  keys, or network credentials.
