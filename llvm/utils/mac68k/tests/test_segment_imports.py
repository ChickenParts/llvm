#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import json
import pathlib
import struct
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_common as common
import mac68k_formats as formats
import mac68k_segments as segments
from mac68k_elf import ELFSection, ELFSymbol


def runtime_payload() -> bytes:
    image = b"\x4e\x71\x4e\x75"
    return common._RUNTIME_HEADER.pack(
        common._RUNTIME_MAGIC,
        common._RUNTIME_VERSION,
        common._RUNTIME_HEADER_SIZE + len(image),
        common._RUNTIME_HEADER_SIZE + len(image),
        0,
    ) + image


class SegmentImportTests(unittest.TestCase):
    def _manifest(self, root: pathlib.Path) -> segments.SegmentManifest:
        path = root / "segments.json"
        path.write_text(
            json.dumps(
                {
                    "version": 1,
                    "resident_exports": ["ResidentBump"],
                    "segments": [
                        {
                            "id": 2,
                            "elf": "segment2.elf",
                            "exports": [
                                {
                                    "name": "Foo",
                                    "symbol": "__mac68k_segment_2_Foo",
                                }
                            ],
                            "imports": ["ResidentBump"],
                        },
                        {
                            "id": 3,
                            "elf": "segment3.elf",
                            "exports": ["Bar"],
                            "imports": ["Foo"],
                        },
                    ],
                }
            ),
            encoding="utf-8",
        )
        return segments.load_manifest(path)

    def test_global_entry_order_and_import_veneers(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            manifest = self._manifest(pathlib.Path(directory_name))
            entries = manifest.entry_map()
            self.assertEqual(entries["ResidentBump"][:2], (1, 1))
            self.assertEqual(entries["Foo"][:2], (2, 2))
            self.assertEqual(entries["Bar"][:2], (3, 3))

            resident = segments.generate_stub_assembly(manifest)
            code_two = segments.generate_import_stub_assembly(
                manifest, 2
            )
            code_three = segments.generate_import_stub_assembly(
                manifest, 3
            )

        self.assertIn("jmp     (50,%a5)", resident)
        self.assertIn("jmp     (58,%a5)", resident)
        self.assertNotIn(".globl ResidentBump", resident)
        self.assertIn("jmp     (42,%a5)", code_two)
        self.assertIn(".globl ResidentBump", code_two)
        self.assertIn("jmp     (50,%a5)", code_three)
        self.assertIn(".globl Foo", code_three)

    def test_rejects_unknown_and_self_imports(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            path = root / "segments.json"
            for imported, message in (
                ("Missing", "unknown"),
                ("Foo", "own export|exports and imports"),
            ):
                path.write_text(
                    json.dumps(
                        {
                            "version": 1,
                            "segments": [
                                {
                                    "id": 2,
                                    "elf": "segment2.elf",
                                    "exports": ["Foo"],
                                    "imports": [imported],
                                }
                            ],
                        }
                    ),
                    encoding="utf-8",
                )
                with self.assertRaisesRegex(
                    common.PackError, message
                ):
                    segments.load_manifest(path)

    def test_code_one_contains_launch_and_resident_entries(self) -> None:
        extension = segments.LinkedSegment(
            2,
            b"\x4e\x75",
            (
                segments.ResolvedExport(
                    "Foo", "__mac68k_segment_2_Foo", 4
                ),
            ),
        )
        resident = (
            segments.ResolvedExport(
                "ResidentBump",
                "ResidentBump",
                4 + common._RUNTIME_HEADER_SIZE + 2,
            ),
        )
        code0, code1, code2 = (
            segments.build_segmented_code_resources(
                runtime_payload(),
                4 + common._RUNTIME_HEADER_SIZE,
                (extension,),
                resident_exports=resident,
            )
        )
        self.assertEqual(
            struct.unpack_from(">IIII", code0.data),
            (56, 0, 24, 32),
        )
        self.assertEqual(
            struct.unpack_from(">HH", code1.data), (0, 2)
        )
        self.assertEqual(
            struct.unpack_from(">HH", code2.data), (16, 1)
        )
        self.assertEqual(
            [
                struct.unpack_from(
                    ">H", code0.data, 20 + index * 8
                )[0]
                for index in range(3)
            ],
            [1, 1, 2],
        )

        fork = formats.build_resource_fork(
            (code0, code1, code2, formats.build_size_resource())
        )
        self.assertEqual(
            segments.verify_segmented_resource_fork(fork),
            (2, 3),
        )

    def test_resolves_resident_symbol_to_runtime_offset(self) -> None:
        image = ELFSection(
            index=1,
            name=".mac68k.image",
            section_type=common.SHT_PROGBITS,
            flags=common.SHF_ALLOC | common.SHF_EXECINSTR,
            address=0,
            offset=0,
            size=8,
            link=0,
            info=0,
            alignment=2,
            entry_size=0,
        )
        table = ELFSection(
            index=2,
            name=".symtab",
            section_type=common.SHT_SYMTAB,
            flags=0,
            address=0,
            offset=0,
            size=16,
            link=0,
            info=0,
            alignment=4,
            entry_size=16,
        )
        symbol = ELFSymbol(
            table=table,
            index=1,
            name="ResidentBump",
            value=2,
            size=2,
            info=0x12,
            other=0,
            section_index=image.index,
        )
        elf = SimpleNamespace(
            source="resident.elf",
            sections=(image, table),
            sections_by_name={image.name: image},
            symbols_for=lambda requested: (
                (symbol,) if requested is table else ()
            ),
        )
        with tempfile.TemporaryDirectory() as directory_name:
            manifest = self._manifest(pathlib.Path(directory_name))
            resolved = segments.resolve_resident_exports(
                elf, manifest
            )
        self.assertEqual(
            resolved,
            (
                segments.ResolvedExport(
                    "ResidentBump",
                    "ResidentBump",
                    4 + common._RUNTIME_HEADER_SIZE + 2,
                ),
            ),
        )

    def test_import_assembler_uses_classic_register_contract(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            manifest = self._manifest(root)
            spec = manifest.segment(2)
            commands: list[list[str]] = []
            with mock.patch.object(
                segments,
                "_run",
                side_effect=lambda command, *, echo: commands.append(
                    list(command)
                ),
            ):
                output = segments._compile_import_stubs(
                    manifest,
                    spec,
                    clang="clang-test",
                    temporary=root,
                    echo=True,
                )

            self.assertEqual(
                output, root / "mac68k-segment-2-imports.o"
            )
            assembly = (
                root / "mac68k-segment-2-imports.s"
            ).read_text(encoding="utf-8")

        self.assertIn("jmp     (42,%a5)", assembly)
        self.assertEqual(len(commands), 1)
        self.assertIn("--target=m68k-unknown-elf", commands[0])
        self.assertIn("-mcpu=M68000", commands[0])
        self.assertIn("-ffixed-a4", commands[0])
        self.assertIn("-ffixed-a5", commands[0])


if __name__ == "__main__":
    unittest.main()
