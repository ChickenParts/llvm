#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import pathlib
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_dc42 as dc42


class DiskCopy42Tests(unittest.TestCase):
    def test_known_checksum_vector(self) -> None:
        self.assertEqual(
            dc42.dc42_checksum(b"\x00\x01\x00\x02"),
            0x40000001,
        )

    def test_common_geometries_round_trip(self) -> None:
        for size, expected in dc42._GEOMETRIES.items():
            with self.subTest(size=size):
                data = bytes((index * 37 + 11) & 0xFF for index in range(size))
                image = dc42.build_dc42(data, name="LLVM Test")
                parsed = dc42.parse_dc42(image)
                self.assertEqual(parsed.name, "LLVM Test")
                self.assertEqual(parsed.data, data)
                self.assertEqual(parsed.tags, b"")
                self.assertEqual(
                    (parsed.encoding, parsed.format_byte), expected
                )
                self.assertTrue(dc42.looks_like_dc42(image))

    def test_tag_checksum_skips_first_record(self) -> None:
        data = bytes(800 * 1024)
        tags = b"ignored-tag!" + b"checked-tag!"
        self.assertEqual(len(tags), 24)
        image = dc42.build_dc42(data, name="Tags", tags=tags)
        parsed = dc42.parse_dc42(image)
        self.assertEqual(parsed.tags, tags)

        modified = bytearray(image)
        modified[dc42._HEADER_SIZE + len(data)] ^= 0xFF
        # Disk Copy's historical tag checksum ignores the first 12 bytes.
        self.assertEqual(dc42.parse_dc42(bytes(modified)).tags, bytes(modified[-24:]))

        modified[-1] ^= 1
        with self.assertRaisesRegex(dc42.PackError, "tag checksum"):
            dc42.parse_dc42(bytes(modified))

    def test_rejects_corruption_and_trailing_data(self) -> None:
        image = bytearray(dc42.build_dc42(bytes(800 * 1024), name="Test"))
        image[-1] ^= 1
        with self.assertRaisesRegex(dc42.PackError, "data checksum"):
            dc42.parse_dc42(bytes(image))

        valid = dc42.build_dc42(bytes(800 * 1024), name="Test")
        with self.assertRaisesRegex(dc42.PackError, "unexpected bytes"):
            dc42.parse_dc42(valid + b"x")
        with self.assertRaisesRegex(dc42.PackError, "truncated"):
            dc42.parse_dc42(valid[:-1])

    def test_rejects_geometry_metadata_mismatch(self) -> None:
        image = bytearray(dc42.build_dc42(bytes(800 * 1024), name="Test"))
        image[0x50] = 3
        with self.assertRaisesRegex(dc42.PackError, "geometry"):
            dc42.parse_dc42(bytes(image))

    def test_custom_geometry_requires_both_bytes(self) -> None:
        data = bytes(1024 * 1024)
        with self.assertRaisesRegex(dc42.PackError, "recognized"):
            dc42.build_dc42(data, name="Custom")
        image = dc42.build_dc42(
            data,
            name="Custom",
            encoding=0x7E,
            format_byte=0x55,
        )
        parsed = dc42.parse_dc42(image)
        self.assertEqual(parsed.data, data)
        self.assertEqual(parsed.encoding, 0x7E)
        self.assertEqual(parsed.format_byte, 0x55)


if __name__ == "__main__":
    unittest.main()
