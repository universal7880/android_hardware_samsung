#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0

"""Add a Samsung DTBH image to an Android v0 boot image."""

import argparse
import hashlib
import struct
from pathlib import Path

BOOT_HEADER = struct.Struct("<8sI4xI4xI8xII")
DT_SIZE_OFFSET = 40
IMAGE_ID_OFFSET = 576
BOOT_HEADER_V0_SIZE = 1632


def align(size, page_size):
    return (size + page_size - 1) & -page_size


def pack_boot_image(boot_image, dt_image):
    dt = dt_image.read_bytes()
    if not dt.startswith(b"DTBH"):
        raise ValueError(f"{dt_image} is not a Samsung DTBH image")

    with boot_image.open("r+b") as image:
        header = image.read(BOOT_HEADER.size)
        if len(header) != BOOT_HEADER.size:
            raise ValueError(f"{boot_image} is missing a boot image header")

        magic, kernel_size, ramdisk_size, second_size, page_size, version = (
            BOOT_HEADER.unpack(header)
        )
        if magic != b"ANDROID!" or version != 0:
            raise ValueError(f"{boot_image} is not an Android v0 boot image")
        if page_size < BOOT_HEADER_V0_SIZE or page_size & (page_size - 1):
            raise ValueError(f"{boot_image} has an invalid page size: {page_size}")

        sizes = (kernel_size, ramdisk_size, second_size)
        payload_end = page_size + sum(align(size, page_size) for size in sizes)
        if image.seek(0, 2) != payload_end:
            raise ValueError(f"{boot_image} has an unexpected payload size")

        # The legacy image ID hashes each unpadded payload followed by its size.
        digest = hashlib.sha1()
        offset = page_size
        for size in sizes:
            image.seek(offset)
            digest.update(image.read(size))
            digest.update(struct.pack("<I", size))
            offset += align(size, page_size)
        digest.update(dt)
        digest.update(struct.pack("<I", len(dt)))

        image.seek(DT_SIZE_OFFSET)
        image.write(struct.pack("<I", len(dt)))
        image.seek(IMAGE_ID_OFFSET)
        image.write(struct.pack("<32s", digest.digest()))
        image.seek(payload_end)
        image.write(dt)
        image.write(bytes(align(len(dt), page_size) - len(dt)))
        image.write(b"SEANDROIDENFORCE")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("boot_image", type=Path)
    parser.add_argument("dt_image", type=Path)
    args = parser.parse_args()
    try:
        pack_boot_image(args.boot_image, args.dt_image)
    except (OSError, ValueError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
