#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import pathlib
import struct
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import llvm_mac68k_pack as pack
import mac68k_appledouble as appledouble
import mac68k_common as common
import mac68k_formats as formats
import mac68k_verify as verify


class AppleDoubleTests(unittest.TestCase):
    @staticmethod
    def _resource_fork() -> bytes:
        runtime = formats.build_runtime_image(b"\x4e\x75", ())
        code_zero, code_one = formats.build_code_resources(
            runtime, common._SEGMENT_HEADER_SIZE + common._RUNTIME_HEADER_SIZE
        )
        size = formats.build_size_resource()
        return formats.build_resource_fork((code_zero, code_one, size))

    def test_version_two_header_and_entries(self) -> None:
        output = appledouble.build_appledouble(
            b"resource fork",
            name="Hello",
            creator="LLVM",
            created=common._APPLESINGLE_EPOCH,
            modified=common._APPLESINGLE_EPOCH,
        )
        magic, version, filler, count = struct.unpack_from(">II16sH", output)
        self.assertEqual(magic, common._APPLEDOUBLE_MAGIC)
        self.assertEqual(version, common._APPLESINGLE_VERSION)
        self.assertEqual(filler, bytes(16))
        self.assertEqual(count, 4)

        parsed = appledouble.parse_appledouble(output)
        self.assertEqual(parsed.real_name, "Hello")
        self.assertEqual(parsed.resource_fork, b"resource fork")
        self.assertNotIn(common._APPLESINGLE_DATA_FORK, parsed.entries)

        descriptors = [
            struct.unpack_from(">III", output, 26 + index * 12)
            for index in range(count)
        ]
        self.assertEqual(descriptors[-1][0], common._APPLESINGLE_RESOURCE_FORK)

    def test_packer_writes_and_verifier_discovers_pair(self) -> None:
        resource_fork = self._resource_fork()
        with tempfile.TemporaryDirectory() as directory_name:
            data_path = pathlib.Path(directory_name) / "Hello"
            written = pack.write_output(
                data_path,
                resource_fork,
                b"unused MacBinary",
                container_format="appledouble",
                name="Hello",
                creator="LLVM",
                timestamp=common._APPLESINGLE_EPOCH,
            )
            header_path = data_path.with_name("._Hello")
            self.assertEqual(written, (data_path, header_path))
            self.assertEqual(data_path.read_bytes(), b"")
            self.assertEqual(
                appledouble.parse_appledouble(header_path.read_bytes()).resource_fork,
                resource_fork,
            )
            self.assertIn("AppleDouble pair", verify.verify(data_path))
            self.assertIn("AppleDouble header", verify.verify(header_path))

    def test_rejects_embedded_data_fork_entry(self) -> None:
        output = bytearray(
            appledouble.build_appledouble(
                b"fork",
                name="Bad",
                created=common._APPLESINGLE_EPOCH,
                modified=common._APPLESINGLE_EPOCH,
            )
        )
        struct.pack_into(">I", output, 26, common._APPLESINGLE_DATA_FORK)
        with self.assertRaisesRegex(common.PackError, "data fork"):
            appledouble.parse_appledouble(bytes(output))

    def test_pair_format_is_not_a_single_linker_container(self) -> None:
        self.assertIn("appledouble", pack._PACKER_FORMATS)
        self.assertNotIn("appledouble", pack._CONTAINER_FORMATS)
        with self.assertRaisesRegex(common.PackError, "single-file"):
            pack.build_container(
                b"resource",
                b"macbinary",
                container_format="appledouble",
                name="Hello",
                creator="LLVM",
                timestamp=common._APPLESINGLE_EPOCH,
            )


if __name__ == "__main__":
    unittest.main()
