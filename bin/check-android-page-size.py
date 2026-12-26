#!/usr/bin/env python3
"""Fail when a 64-bit native library in an APK or app bundle cannot load on
Android devices with 16 KB memory pages. Google Play rejects such builds.

Usage: check-android-page-size.py <file.aab|file.apk>...
"""

import struct
import sys
import zipfile

PAGE_SIZE = 16384
PT_LOAD = 1


def load_alignment(elf: bytes) -> int:
    """Returns the smallest alignment of the loadable segments of a 64-bit ELF file."""
    header_offset = struct.unpack_from("<Q", elf, 32)[0]
    entry_size, count = struct.unpack_from("<HH", elf, 54)
    entries = [header_offset + index * entry_size for index in range(count)]
    return min(
        struct.unpack_from("<Q", elf, entry + 48)[0]
        for entry in entries
        if struct.unpack_from("<I", elf, entry)[0] == PT_LOAD
    )


def main(paths: list[str]) -> int:
    checked = 0
    failed = False
    for path in paths:
        with zipfile.ZipFile(path) as archive:
            for name in archive.namelist():
                if not name.endswith(".so") or not ("/arm64-v8a/" in name or "/x86_64/" in name):
                    continue
                alignment = load_alignment(archive.read(name))
                checked += 1
                ok = alignment >= PAGE_SIZE
                failed = failed or not ok
                print(f"{'ok  ' if ok else 'FAIL'} {alignment:>6} {path}: {name}")
    if checked == 0:
        print("no 64-bit native libraries found", file=sys.stderr)
        return 1
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
