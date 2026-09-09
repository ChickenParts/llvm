#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import llvm_mac68k_pack as pack
import mac68k_binhex as binhex
import mac68k_common as common
import mac68k_formats as formats
import mac68k_segment_container as segment_container
import mac68k_verify as verify
import mac68k_verify_dispatch as dispatch
from mac68k_common import PackError


def application_resource_fork() -> bytes:
    image = b"\x4e\x71\x4e\x75"
    image_size = common._RUNTIME_HEADER_SIZE + len(image)
    runtime = common._RUNTIME_HEADER.pack(
        common._RUNTIME_MAGIC,
        common._RUNTIME_VERSION,
        image_size,
        image_size,
        0,
    ) + image
    code_zero, code_one = formats.build_code_resources(
        runtime,
        common._SEGMENT_HEADER_SIZE + common._RUNTIME_HEADER_SIZE,
    )
    return formats.build_resource_fork(
        (code_zero, code_one, formats.build_size_resource())
    )


class BinHexIntegrationTests(unittest.TestCase):
    def test_packer_builds_verifiable_binhex(self) -> None:
        resource_fork = application_resource_fork()
        output = pack.build_container(
            resource_fork,
            b"unused MacBinary sidecar",
            container_format="binhex",
            name="Application",
            creator="LLVM",
            timestamp=common._MAC_EPOCH,
        )
        decoded = binhex.parse_binhex(output)
        self.assertEqual(decoded.resource_fork, resource_fork)
        self.assertEqual(decoded.file_type, "APPL")

        with tempfile.TemporaryDirectory() as directory_name:
            path = pathlib.Path(directory_name) / "Application.hqx"
            path.write_bytes(output)
            result = verify.verify(path)
            unified = dispatch.verify(path)

        self.assertIn("BinHex 4.0", result)
        self.assertIn("load-time rebases", result)
        self.assertIn("BinHex 4.0", unified)

    def test_segment_container_round_trip_preserves_finder_metadata(self) -> None:
        resource_fork = application_resource_fork()
        with tempfile.TemporaryDirectory() as directory_name:
            path = pathlib.Path(directory_name) / "Segmented.hqx"
            written = segment_container.write_container(
                path,
                resource_fork,
                container_format="binhex",
                name="Segmented",
                creator="TEST",
                finder_flags=0xA400,
            )
            decoded = segment_container.read_container(path)

        self.assertEqual(written, (path,))
        self.assertEqual(decoded.resource_fork, resource_fork)
        self.assertEqual(decoded.name, "Segmented")
        self.assertEqual(decoded.creator, "TEST")
        self.assertEqual(decoded.container_format, "binhex")
        self.assertEqual(decoded.finder_flags, 0xA000)

    def test_segment_container_rejects_wrong_type_or_data_fork(self) -> None:
        resource_fork = application_resource_fork()
        cases = (
            (
                binhex.build_binhex(
                    resource_fork,
                    name="Text",
                    creator="LLVM",
                    file_type="TEXT",
                ),
                "not an APPL",
            ),
            (
                binhex.build_binhex(
                    resource_fork,
                    name="Data",
                    creator="LLVM",
                    data_fork=b"unexpected",
                ),
                "non-empty data fork",
            ),
        )
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            for index, (payload, message) in enumerate(cases):
                with self.subTest(message=message):
                    path = root / f"Bad-{index}.hqx"
                    path.write_bytes(payload)
                    with self.assertRaisesRegex(PackError, message):
                        segment_container.read_container(path)


if __name__ == "__main__":
    unittest.main()
