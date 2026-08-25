#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import os
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_dc42 as dc42
import mac68k_formats as formats
import mac68k_image as image
from mac68k_segment_container import ContainerImage


class HFSImageTests(unittest.TestCase):
    @staticmethod
    def _resource_fork() -> bytes:
        return formats.build_resource_fork(
            (
                formats.Resource(
                    b"STR ",
                    128,
                    b"\x05Hello",
                    attributes=0x20,
                    name=b"Greeting",
                ),
            )
        )

    def test_raw_hfs_round_trip_preserves_application_metadata(self) -> None:
        resource_fork = self._resource_fork()
        application = ContainerImage(
            resource_fork,
            "Sample",
            "TEST",
            "resource-fork",
            0x2040,
        )
        with mock.patch.dict(
            os.environ, {"SOURCE_DATE_EPOCH": "946684800"}, clear=False
        ):
            raw = image.build_hfs_application(
                application,
                size=800 * 1024,
                volume_name="LLVM Tests",
                file_name="Sample",
            )
            second = image.build_hfs_application(
                application,
                size=800 * 1024,
                volume_name="LLVM Tests",
                file_name="Sample",
            )

        self.assertEqual(raw, second)
        self.assertEqual(len(raw), 800 * 1024)
        self.assertEqual(raw[1024:1026], b"BD")
        name, app = image.verify_hfs_application(
            raw,
            file_name="Sample",
            expected_resource_fork=resource_fork,
            expected_creator=b"TEST",
            expected_finder_flags=0x2040,
        )
        self.assertEqual(name, "Sample")
        self.assertEqual(bytes(app.data), b"")

    def test_dc42_round_trip_contains_the_same_hfs_volume(self) -> None:
        application = ContainerImage(
            self._resource_fork(),
            "Sample",
            "TEST",
            "resource-fork",
            0,
        )
        raw = image.build_hfs_application(
            application,
            size=1440 * 1024,
            volume_name="LLVM Tests",
            file_name="Sample",
        )
        wrapped = dc42.build_dc42(raw, name="LLVM Tests")
        parsed = dc42.parse_dc42(wrapped)
        self.assertEqual(parsed.data, raw)
        self.assertEqual((parsed.encoding, parsed.format_byte), (3, 0x22))
        image.verify_hfs_application(
            parsed.data,
            file_name="Sample",
            expected_resource_fork=application.resource_fork,
            expected_creator=b"TEST",
        )

    def test_create_reads_macbinary_and_verify_auto_detects_dc42(self) -> None:
        resource_fork = self._resource_fork()
        macbinary = formats.build_macbinary(
            resource_fork,
            name="Sample",
            creator="TEST",
            finder_flags=0x2040,
            created=None,
            modified=None,
        )
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            source = root / "Sample.bin"
            output = root / "Sample.img"
            source.write_bytes(macbinary)

            selected, output_size = image.create_image(
                source,
                output,
                size=800 * 1024,
                volume_name="LLVM Tests",
                file_name=None,
                output_format=None,
            )
            result = image.verify_image(output)

        self.assertEqual(selected, "dc42")
        self.assertEqual(output_size, dc42._HEADER_SIZE + 800 * 1024)
        self.assertIn("Disk Copy 4.2", result)
        self.assertIn("application 'Sample'", result)
        self.assertIn("creator 'TEST'", result)

    def test_name_and_size_validation(self) -> None:
        application = ContainerImage(
            self._resource_fork(),
            "Sample",
            "TEST",
            "resource-fork",
        )
        for kwargs, message in (
            (
                {"size": 123, "volume_name": "Disk", "file_name": "App"},
                "size",
            ),
            (
                {
                    "size": 800 * 1024,
                    "volume_name": "x" * 28,
                    "file_name": "App",
                },
                "volume name",
            ),
            (
                {
                    "size": 800 * 1024,
                    "volume_name": "Disk",
                    "file_name": "x" * 32,
                },
                "application name",
            ),
        ):
            with self.subTest(kwargs=kwargs):
                with self.assertRaisesRegex(image.PackError, message):
                    image.build_hfs_application(application, **kwargs)

    def test_verifier_rejects_non_hfs_bytes(self) -> None:
        with self.assertRaisesRegex(image.PackError, "invalid byte length"):
            image.verify_hfs_application(b"not an image")
        with self.assertRaisesRegex(image.PackError, "invalid HFS"):
            image.verify_hfs_application(bytes(800 * 1024))


if __name__ == "__main__":
    unittest.main()
