# Bullhead LK menu source

This directory records the LK2nd menu sources used for the Bullhead dual-boot
3-second countdown. The snapshot is from `Goodwu/lk2nd` commit
`83108a35761e7e09613d0cf398e7fffb66c79227` on the `bullhead-dualboot` branch.

The implementation is a source snapshot, not a standalone LK build tree. A
complete LK2nd checkout and the `arm-none-eabi-` toolchain are still required
to rebuild the LK outer image. The resulting 32 MiB sealed outer image must be
used as `--lk-base` by `scripts/build-baseline.sh`.

The same LK outer image is used for both `rev-10` and `rev-101`; the build
script must repack both Linux slots so their descriptors and kernel payloads
match the new outer image.

Source files:

- `app/aboot/bullhead-menu.c`: 3-second deadline and per-second callback.
- `app/aboot/bullhead-menu-hw.c`: framebuffer prompt and digit redraw.
- `app/aboot/bullhead-menu.h`: menu callback interface.
