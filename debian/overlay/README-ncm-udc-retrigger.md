# NCM UDC delayed-bind retrigger

This overlay includes a udev-triggered one-shot service for the single tested
case where the USB Device Controller (UDC) appears after the boot-time NCM
gadget setup has already run. The udev rule and the helper were deployed on
the Bullhead device byte-for-byte as shipped here; the unit shipped here is a
later adaptation of the device unit to the overlay layout (three lines, see
below) and has not itself been run on the device. The delayed first NCM
gadget bind with the device unit succeeded once on 2026-12-29; see the
associated research record under
`research/bullhead-charge-port/ncm-udc-retrigger-20261229/` for its device log.

The files are:

- `etc/udev/rules.d/90-nexus-usb-ncm-udc.rules` — requests the retrigger unit
  when a non-remove UDC event arrives. Byte-identical to the device copy.
- `usr/lib/systemd/system/nexus-usb-ncm-udc-retrigger.service` — one-shot unit
  started by that udev request. The overlay copy is the device unit with three
  adaptations to the overlay layout (see below); it lives in
  `/usr/lib/systemd/system/` like the other overlay units, whereas the device
  deployment used `/etc/systemd/system/`.
- `usr/local/libexec/nexus-usb-ncm-udc-retrigger` — serialized helper that
  checks for a usable UDC and safely binds or creates the expected NCM gadget.
  Byte-identical to the device copy (mode 0755).

## Overlay adaptations of the unit

The device deployment ran against the device-local gadget script
`/usr/local/sbin/nexus-usb-ncm-gadget` and boot unit
`nexus-usb-ncm-gadget.service`. This overlay keeps its gadget script at
`/usr/local/libexec/nexus-usb-ncm-gadget` and its boot unit is
`nexus-usb-ncm.service`, so the unit differs from the device copy only in:

- `Environment=NEXUS_NCM_ORIG_SCRIPT=/usr/local/libexec/nexus-usb-ncm-gadget`
  (the helper already honours this variable; the helper itself is unchanged).
- `After=nexus-usb-ncm.service sys-kernel-config.mount`.
- `Requisite=nexus-usb-ncm.service`: the retrigger only runs while the boot
  gadget unit is active. `nexus-usb-ncm.service` is `RemainAfterExit=yes` and
  exits 0 when no UDC is present ("skipping"), so it stays active in exactly
  the delayed-UDC case this service exists for. The retrigger is refused in
  every other state of that unit — not started yet, stopped, or failed — and
  a refused udev-triggered start is not replayed when the unit later becomes
  active. `After=` only orders jobs that are both queued; it does not start
  the boot unit. So this service covers "boot unit finished, UDC appears
  later"; a UDC that appears before the boot unit has run is left to the boot
  unit's own 4 s wait.

The service has no `[Install]` section or `WantedBy=` boot target. It is
started by the udev rule when a UDC appears, so installing this unit does not
independently trigger gadget creation at boot. The helper does not change USB
role or OTG state. Ordering plus `Requisite` keep it behind the boot unit, but
the original gadget script is not lock-serialised against other binders; the
helper serialises only against itself.

## Rollback

Remove these three files, then reload udev rules and systemd units:

```sh
sudo rm -f /etc/udev/rules.d/90-nexus-usb-ncm-udc.rules \
  /usr/lib/systemd/system/nexus-usb-ncm-udc-retrigger.service \
  /usr/local/libexec/nexus-usb-ncm-udc-retrigger
sudo udevadm control --reload
sudo systemctl daemon-reload
```

This is limited to the tested delayed first UDC appearance that permits the
initial NCM gadget bind. It does not solve host mode during boot, races with
the original gadget script or other binders, or long-term reliability.
