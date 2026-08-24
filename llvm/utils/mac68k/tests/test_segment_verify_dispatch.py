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

import mac68k_common as common
import mac68k_formats as formats
import mac68k_segment_code as segment_code
import mac68k_segment_elf as segment_elf
import mac68k_verify_dispatch as dispatch


class UnifiedVerifierTests(unittest.TestCase):
    @staticmethod
    def _runtime_payload() -> bytes:
        if hasattr(common, "_RUNTIME_HEADER"):
            header = common._RUNTIME_HEADER.pack(
                common._RUNTIME_MAGIC,
                common._RUNTIME_VERSION,
                common._RUNTIME_HEADER_SIZE + 2,
                common._RUNTIME_HEADER_SIZE + 2,
                0,
            )
            return header + b"\x4e\x75"
        return (
            common._RUNTIME_MAGIC
            + struct.pack(
                ">IIII",
                common._RUNTIME_VERSION,
                common._RUNTIME_HEADER_SIZE + 2,
                common._RUNTIME_HEADER_SIZE + 2,
                0,
            )
            + b"\x4e\x75"
        )

    def test_segmented_resource_fork(self) -> None:
        extension = segment_elf.LinkedSegment(
            segment_id=2,
            payload=b"\x4e\x75",
            exports=(
                segment_elf.ResolvedExport("Extension", "Extension", 4),
            ),
        )
        code_zero, code_one, code_two = (
            segment_code.build_segmented_code_resources(
                self._runtime_payload(),
                common._SEGMENT_HEADER_SIZE + common._RUNTIME_HEADER_SIZE,
                (extension,),
            )
        )
        resource_fork = formats.build_resource_fork(
            (code_zero, code_one, code_two, formats.build_size_resource())
        )
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory) / "Segmented.rsrc"
            path.write_bytes(resource_fork)
            result = dispatch.verify(path)
        self.assertIn("2 CODE segments", result)
        self.assertIn("2 jump-table entries", result)

    def test_original_resource_fork_delegates(self) -> None:
        runtime = self._runtime_payload()
        code_zero, code_one = formats.build_code_resources(
            runtime, common._SEGMENT_HEADER_SIZE + common._RUNTIME_HEADER_SIZE
        )
        resource_fork = formats.build_resource_fork(
            (code_zero, code_one, formats.build_size_resource())
        )
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory) / "Original.bin"
            path.write_bytes(
                formats.build_macbinary(
                    resource_fork,
                    name="Original",
                    created=common._MAC_EPOCH,
                    modified=common._MAC_EPOCH,
                )
            )
            result = dispatch.verify(path)
        self.assertIn("load-time rebases", result)


if __name__ == "__main__":
    unittest.main()
