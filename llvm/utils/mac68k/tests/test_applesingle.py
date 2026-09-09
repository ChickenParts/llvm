#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import datetime
import pathlib
import struct
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_applesingle as applesingle
import mac68k_common as common
import mac68k_formats as formats
import mac68k_verify as verify


class AppleSingleTests(unittest.TestCase):
    def test_version_two_header_and_entries(self) -> None:
        output = applesingle.build_applesingle(
            b"resource fork",
            name="Hello",
            creator="LLVM",
            created=common._APPLESINGLE_EPOCH,
            modified=common._APPLESINGLE_EPOCH,
        )
        magic, version, filler, count = struct.unpack_from(">II16sH", output)
        self.assertEqual(magic, common._APPLESINGLE_MAGIC)
        self.assertEqual(version, common._APPLESINGLE_VERSION)
        self.assertEqual(filler, bytes(16))
        self.assertEqual(count, 5)

        parsed = applesingle.parse_applesingle(output)
        self.assertEqual(parsed.real_name, "Hello")
        self.assertEqual(parsed.resource_fork, b"resource fork")
        self.assertEqual(
            set(parsed.entries),
            {
                common._APPLESINGLE_DATA_FORK,
                common._APPLESINGLE_RESOURCE_FORK,
                common._APPLESINGLE_REAL_NAME,
                common._APPLESINGLE_FILE_DATES,
                common._APPLESINGLE_FINDER_INFO,
            },
        )
        self.assertEqual(parsed.entries[common._APPLESINGLE_DATA_FORK], b"")

    def test_finder_info_and_dates(self) -> None:
        timestamp = common._APPLESINGLE_EPOCH + datetime.timedelta(seconds=1234)
        output = applesingle.build_applesingle(
            b"fork",
            name="Application",
            creator="TEST",
            finder_flags=0x2040,
            created=timestamp,
            modified=timestamp,
        )
        entries = applesingle.parse_applesingle(output).entries
        finder = entries[common._APPLESINGLE_FINDER_INFO]
        self.assertEqual(len(finder), 32)
        self.assertEqual(finder[:4], b"APPL")
        self.assertEqual(finder[4:8], b"TEST")
        self.assertEqual(struct.unpack_from(">H", finder, 8)[0], 0x2040)
        self.assertEqual(finder[10:], bytes(22))

        dates = struct.unpack(">iiii", entries[common._APPLESINGLE_FILE_DATES])
        self.assertEqual(dates, (1234, 1234, -(1 << 31), -(1 << 31)))

    def test_data_fork_descriptor_is_last(self) -> None:
        output = applesingle.build_applesingle(
            b"resource",
            data_fork=b"data",
            name="Forked",
            created=common._APPLESINGLE_EPOCH,
            modified=common._APPLESINGLE_EPOCH,
        )
        count = struct.unpack_from(">H", output, 24)[0]
        descriptors = [
            struct.unpack_from(">III", output, 26 + index * 12)
            for index in range(count)
        ]
        self.assertEqual(descriptors[-1][0], common._APPLESINGLE_DATA_FORK)
        self.assertEqual(descriptors[-1][2], 4)
        self.assertEqual(descriptors[-1][1] % 4, 0)

    def test_rejects_overlapping_entry(self) -> None:
        output = bytearray(
            applesingle.build_applesingle(
                b"fork",
                name="Bad",
                created=common._APPLESINGLE_EPOCH,
                modified=common._APPLESINGLE_EPOCH,
            )
        )
        first_offset = struct.unpack_from(">I", output, 30)[0]
        struct.pack_into(">I", output, 42, first_offset)
        with self.assertRaisesRegex(common.PackError, "overlapping"):
            applesingle.parse_applesingle(bytes(output))

    def test_verifier_accepts_all_container_formats(self) -> None:
        runtime = formats.build_runtime_image(b"\x4e\x75", ())
        code_zero, code_one = formats.build_code_resources(
            runtime, common._SEGMENT_HEADER_SIZE + common._RUNTIME_HEADER_SIZE
        )
        size = formats.build_size_resource()
        resource_fork = formats.build_resource_fork((code_zero, code_one, size))
        timestamp = common._APPLESINGLE_EPOCH
        containers = {
            "MacBinary": formats.build_macbinary(
                resource_fork,
                name="Hello",
                created=common._MAC_EPOCH,
                modified=common._MAC_EPOCH,
            ),
            "AppleSingle": applesingle.build_applesingle(
                resource_fork,
                name="Hello",
                created=timestamp,
                modified=timestamp,
            ),
            "resource fork": resource_fork,
        }
        with tempfile.TemporaryDirectory() as directory_name:
            directory = pathlib.Path(directory_name)
            for label, data in containers.items():
                with self.subTest(container=label):
                    path = directory / label.replace(" ", "-")
                    path.write_bytes(data)
                    self.assertIn(label, verify.verify(path))


if __name__ == "__main__":
    unittest.main()
