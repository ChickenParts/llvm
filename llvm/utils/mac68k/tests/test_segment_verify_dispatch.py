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
    def _runtime_payload(
        image: bytes = b"\x4e\x75",
        relocation_offsets: tuple[int, ...] = (),
    ) -> bytes:
        image_size = common._RUNTIME_HEADER_SIZE + len(image)
        header = common._RUNTIME_HEADER.pack(
            common._RUNTIME_MAGIC,
            common._RUNTIME_VERSION,
            image_size,
            image_size,
            len(relocation_offsets),
        )
        table = b"".join(
            struct.pack(">H", offset)
            for offset in relocation_offsets
        )
        return header + image + table

    @staticmethod
    def _runtime_with_rebase() -> bytes:
        return UnifiedVerifierTests._runtime_payload(
            b"\x4e\x71\x4e\x75",
            (common._RUNTIME_HEADER_SIZE,),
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

    def test_valid_resident_entry_stays_inside_linked_image(self) -> None:
        resident = segment_elf.ResolvedExport(
            "Resident",
            "Resident",
            common._SEGMENT_HEADER_SIZE
            + common._RUNTIME_HEADER_SIZE
            + 2,
        )
        code_zero, code_one = (
            segment_code.build_segmented_code_resources(
                self._runtime_with_rebase(),
                common._SEGMENT_HEADER_SIZE
                + common._RUNTIME_HEADER_SIZE,
                (),
                resident_exports=(resident,),
            )
        )
        resource_fork = formats.build_resource_fork(
            (code_zero, code_one, formats.build_size_resource())
        )
        self.assertEqual(
            segment_code.verify_segmented_resource_fork(resource_fork),
            (1, 2),
        )

    def test_builder_rejects_resident_entry_in_rebase_table(self) -> None:
        table_offset = (
            common._SEGMENT_HEADER_SIZE
            + common._RUNTIME_HEADER_SIZE
            + 4
        )
        resident = segment_elf.ResolvedExport(
            "BadResident", "BadResident", table_offset
        )
        with self.assertRaisesRegex(
            common.PackError, "runtime image"
        ):
            segment_code.build_segmented_code_resources(
                self._runtime_with_rebase(),
                common._SEGMENT_HEADER_SIZE
                + common._RUNTIME_HEADER_SIZE,
                (),
                resident_exports=(resident,),
            )

    def test_segmented_verifier_rejects_entry_in_rebase_table(self) -> None:
        resident = segment_elf.ResolvedExport(
            "Resident",
            "Resident",
            common._SEGMENT_HEADER_SIZE
            + common._RUNTIME_HEADER_SIZE
            + 2,
        )
        code_zero, code_one = (
            segment_code.build_segmented_code_resources(
                self._runtime_with_rebase(),
                common._SEGMENT_HEADER_SIZE
                + common._RUNTIME_HEADER_SIZE,
                (),
                resident_exports=(resident,),
            )
        )
        corrupted = bytearray(code_zero.data)
        table_offset = (
            common._SEGMENT_HEADER_SIZE
            + common._RUNTIME_HEADER_SIZE
            + 4
        )
        struct.pack_into(">H", corrupted, 16 + 8, table_offset)
        resource_fork = formats.build_resource_fork(
            (
                formats.Resource(b"CODE", 0, bytes(corrupted)),
                code_one,
                formats.build_size_resource(),
            )
        )
        with self.assertRaisesRegex(
            common.PackError, "runtime metadata"
        ):
            segment_code.verify_segmented_resource_fork(resource_fork)

    def test_original_verifier_rejects_entry_in_rebase_table(self) -> None:
        code_zero, code_one = formats.build_code_resources(
            self._runtime_with_rebase(),
            common._SEGMENT_HEADER_SIZE + common._RUNTIME_HEADER_SIZE,
        )
        corrupted = bytearray(code_zero.data)
        table_offset = (
            common._SEGMENT_HEADER_SIZE
            + common._RUNTIME_HEADER_SIZE
            + 4
        )
        struct.pack_into(">H", corrupted, 16, table_offset)
        resource_fork = formats.build_resource_fork(
            (
                formats.Resource(b"CODE", 0, bytes(corrupted)),
                code_one,
                formats.build_size_resource(),
            )
        )
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory) / "Corrupt.rsrc"
            path.write_bytes(resource_fork)
            with self.assertRaisesRegex(
                common.PackError, "runtime image"
            ):
                dispatch.verify(path)


if __name__ == "__main__":
    unittest.main()
