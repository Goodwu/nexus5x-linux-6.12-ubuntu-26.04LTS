#!/usr/bin/env python3
"""Embed a public-fork Android boot image into the 32 MiB LK2nd layout.

The LK outer image and Android slot are supplied by an existing, sealed
32 MiB boot image.  Only the Linux slot and its N5XDBT0 descriptor are
changed.  This does not rebuild LK2nd itself.
"""

import argparse
import hashlib
import struct
import zlib
from pathlib import Path


SIZE = 0x2000000
ANDROID = 0x80000
LINUX = 0xDDA000
DESCRIPTOR = 0x1FFF000
PAGE = 0x1000


def sha(value: bytes) -> str:
    return hashlib.sha256(value).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", type=Path, required=True)
    parser.add_argument("--boot", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    base = args.base.read_bytes()
    inner = args.boot.read_bytes()
    assert len(base) == SIZE, (args.base, len(base))
    assert len(inner) % PAGE == 0 and inner, (args.boot, len(inner))
    assert LINUX + len(inner) <= DESCRIPTOR, len(inner)

    magic, version, offset, old_length, old_crc = struct.unpack_from(
        "<8sIIII", base, DESCRIPTOR
    )
    assert (magic, version, offset) == (b"N5XDBT0\0", 0, LINUX)
    assert old_length and old_length % PAGE == 0
    assert zlib.crc32(base[LINUX : LINUX + old_length]) == old_crc
    assert not any(base[LINUX + old_length : DESCRIPTOR])

    result = bytearray(base)
    result[LINUX:DESCRIPTOR] = b"\0" * (DESCRIPTOR - LINUX)
    result[LINUX : LINUX + len(inner)] = inner
    struct.pack_into("<II", result, DESCRIPTOR + 16, len(inner), zlib.crc32(inner))
    result = bytes(result)

    assert len(result) == SIZE
    assert result[:LINUX] == base[:LINUX]
    assert result[LINUX : LINUX + len(inner)] == inner
    assert result[DESCRIPTOR + 24 :] == base[DESCRIPTOR + 24 :]
    assert zlib.crc32(result[LINUX : LINUX + len(inner)]) == struct.unpack_from(
        "<I", result, DESCRIPTOR + 20
    )[0]

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(result)
    print(f"base_sha256={sha(base)}")
    print(f"boot_sha256={sha(inner)}")
    print(f"output_sha256={sha(result)}")
    print(f"linux_slot=0x{LINUX:x}..0x{LINUX + len(inner):x}")
    print(f"descriptor_length=0x{old_length:x}->0x{len(inner):x}")
    print(f"descriptor_crc32={old_crc:08x}->{zlib.crc32(inner):08x}")


if __name__ == "__main__":
    main()
