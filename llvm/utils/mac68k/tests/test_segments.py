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

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_common as common
import mac68k_formats as formats
import mac68k_resources as resource_parser
import mac68k_segments as segments


def make_segment_elf(*, relocation_type: int = common.R_68K_PC16) -> bytes:
    payload = b"\x4e\x71\x4e\x75\x4e\x75"  # nop; rts; rts
    shstr = b"\0.mac68k.segment\0.rela.mac68k.segment\0.symtab\0.strtab\0.shstrtab\0"
    names = {
        name: shstr.index(name.encode("ascii"))
        for name in (
            ".mac68k.segment",
            ".rela.mac68k.segment",
            ".symtab",
            ".strtab",
            ".shstrtab",
        )
    }
    strtab = b"\0__mac68k_segment_2_Foo\0local\0"
    symtab = bytes(16)
    symtab += struct.pack(
        ">IIIBBH",
        strtab.index(b"__mac68k_segment_2_Foo"),
        2,
        2,
        0x12,  # STB_GLOBAL | STT_FUNC
        0,
        1,
    )
    symtab += struct.pack(
        ">IIIBBH",
        strtab.index(b"local"),
        4,
        2,
        0x02,
        0,
        1,
    )
    rela = struct.pack(">IIi", 0, (2 << 8) | relocation_type, 0)

    ehdr_size = 52
    payload_offset = ehdr_size
    cursor = payload_offset + len(payload)
    rela_offset = cursor
    cursor += len(rela)
    symtab_offset = cursor
    cursor += len(symtab)
    strtab_offset = cursor
    cursor += len(strtab)
    shstr_offset = cursor
    cursor += len(shstr)
    shoff = (cursor + 3) & ~3

    sections = [
        (0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
        (
            names[".mac68k.segment"],
            common.SHT_PROGBITS,
            common.SHF_ALLOC | common.SHF_EXECINSTR,
            0,
            payload_offset,
            len(payload),
            0,
            0,
            2,
            0,
        ),
        (
            names[".rela.mac68k.segment"],
            common.SHT_RELA,
            0,
            0,
            rela_offset,
            len(rela),
            3,
            1,
            4,
            12,
        ),
        (
            names[".symtab"],
            common.SHT_SYMTAB,
            0,
            0,
            symtab_offset,
            len(symtab),
            4,
            1,
            4,
            16,
        ),
        (
            names[".strtab"],
            common.SHT_STRTAB,
            0,
            0,
            strtab_offset,
            len(strtab),
            0,
            0,
            1,
            0,
        ),
        (
            names[".shstrtab"],
            common.SHT_STRTAB,
            0,
            0,
            shstr_offset,
            len(shstr),
            0,
            0,
            1,
            0,
        ),
    ]

    ident = bytearray(16)
    ident[:4] = b"\x7fELF"
    ident[4] = 1
    ident[5] = 2
    ident[6] = 1
    header = struct.pack(
        ">16sHHIIIIIHHHHHH",
        bytes(ident),
        common.ET_EXEC,
        common.EM_68K,
        1,
        0,
        0,
        shoff,
        0,
        ehdr_size,
        0,
        0,
        40,
        len(sections),
        5,
    )
    output = bytearray(header)
    output += payload
    output += rela
    output += symtab
    output += strtab
    output += shstr
    output += bytes(shoff - len(output))
    for section in sections:
        output += struct.pack(">IIIIIIIIII", *section)
    return bytes(output)


def runtime_payload() -> bytes:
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


class SegmentTests(unittest.TestCase):
    def test_segmented_code_resources(self) -> None:
        extension = segments.LinkedSegment(
            segment_id=2,
            payload=b"\x4e\x75\x4e\x75",
            exports=(
                segments.ResolvedExport("Foo", "__mac68k_segment_2_Foo", 4),
                segments.ResolvedExport("Bar", "__mac68k_segment_2_Bar", 6),
            ),
        )
        code0, code1, code2 = segments.build_segmented_code_resources(
            runtime_payload(), 4 + common._RUNTIME_HEADER_SIZE, (extension,)
        )
        self.assertEqual(struct.unpack_from(">IIII", code0.data), (56, 0, 24, 32))
        self.assertEqual(
            [struct.unpack_from(">HHHH", code0.data, 16 + index * 8) for index in range(3)],
            [
                (4 + common._RUNTIME_HEADER_SIZE, 0x3F3C, 1, 0xA9F0),
                (4, 0x3F3C, 2, 0xA9F0),
                (6, 0x3F3C, 2, 0xA9F0),
            ],
        )
        self.assertEqual(struct.unpack_from(">HH", code1.data), (0, 1))
        self.assertEqual(struct.unpack_from(">HH", code2.data), (8, 2))
        fork = formats.build_resource_fork(
            (code0, code1, code2, formats.build_size_resource())
        )
        self.assertEqual(segments.verify_segmented_resource_fork(fork), (2, 3))

    def test_stub_generation_uses_tail_jumps(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            manifest_path = root / "segments.json"
            manifest_path.write_text(
                json.dumps(
                    {
                        "version": 1,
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
                            },
                            {
                                "id": 3,
                                "elf": "segment3.elf",
                                "exports": ["Bar"],
                            },
                        ],
                    }
                ),
                encoding="utf-8",
            )
            manifest = segments.load_manifest(manifest_path)
            assembly = segments.generate_stub_assembly(manifest)
            self.assertIn("jmp     (42,%a5)", assembly)
            self.assertIn("jmp     (50,%a5)", assembly)
            self.assertNotIn("jsr", assembly)
            self.assertIn("; resident veneer for Foo: CODE 2, jump-table entry 1", assembly)
            self.assertIn(".globl Foo", assembly)
            self.assertIn(".globl Bar", assembly)

    def test_resolves_pure_pc_relative_segment(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            elf_path = root / "segment2.elf"
            elf_path.write_bytes(make_segment_elf())
            spec = segments.SegmentSpec(
                2,
                elf_path,
                (
                    segments.SegmentExport(
                        "Foo", "__mac68k_segment_2_Foo"
                    ),
                ),
            )
            linked = segments.resolve_segment(spec)
            self.assertEqual(linked.segment_id, 2)
            self.assertEqual(linked.payload, b"\x4e\x71\x4e\x75\x4e\x75")
            self.assertEqual(linked.exports[0].offset, 6)

    def test_rejects_absolute_segment_relocation(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            elf_path = root / "segment2.elf"
            elf_path.write_bytes(make_segment_elf(relocation_type=common.R_68K_32))
            spec = segments.SegmentSpec(
                2,
                elf_path,
                (segments.SegmentExport("Foo", "__mac68k_segment_2_Foo"),),
            )
            with self.assertRaisesRegex(common.PackError, "non-PC-relative"):
                segments.resolve_segment(spec)


    def test_repack_application_preserves_resources(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            elf_path = root / "segment2.elf"
            elf_path.write_bytes(make_segment_elf())
            manifest_path = root / "segments.json"
            manifest_path.write_text(
                json.dumps(
                    {
                        "version": 1,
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
                            }
                        ],
                    }
                ),
                encoding="utf-8",
            )
            base_code0, base_code1 = formats.build_code_resources(
                runtime_payload(), 4 + common._RUNTIME_HEADER_SIZE
            )
            greeting = formats.Resource(
                b"STR ", 128, b"\x05Hello", attributes=4, name=b"Greeting"
            )
            base_fork = formats.build_resource_fork(
                (base_code0, base_code1, formats.build_size_resource(), greeting)
            )
            base = segments.ContainerImage(
                base_fork, "Hello", "LLVM", "resource-fork"
            )
            output, linked = segments.repack_application(
                base, segments.load_manifest(manifest_path)
            )
            self.assertEqual(len(linked), 1)
            self.assertEqual(segments.verify_segmented_resource_fork(output), (2, 2))
            resources = {
                (resource.resource_type, resource.resource_id): resource
                for resource in resource_parser.parse_resource_fork(output)
            }
            self.assertEqual(resources[(b"STR ", 128)], greeting)
            self.assertIn((b"CODE", 2), resources)

    def test_read_container_detects_macbinary_revision(self) -> None:
        code0, code1 = formats.build_code_resources(b"\x4e\x75", 4)
        fork = formats.build_resource_fork(
            (code0, code1, formats.build_size_resource())
        )
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            path = root / "Hello.bin"
            path.write_bytes(
                formats.build_macbinary(
                    fork,
                    name="Hello",
                    creator="TEST",
                    finder_flags=0x2040,
                    created=common._MAC_EPOCH,
                    modified=common._MAC_EPOCH,
                )
            )
            image = segments.read_container(path)
            self.assertEqual(image.name, "Hello")
            self.assertEqual(image.creator, "TEST")
            self.assertEqual(image.container_format, "macbinary")
            self.assertEqual(image.finder_flags, 0x2040)
            self.assertEqual(image.resource_fork, fork)


    def test_rejects_nonempty_macbinary_data_fork(self) -> None:
        code0, code1 = formats.build_code_resources(b"\x4e\x75", 4)
        fork = formats.build_resource_fork(
            (code0, code1, formats.build_size_resource())
        )
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory) / "Hello.bin"
            path.write_bytes(
                formats.build_macbinary(
                    fork,
                    name="Hello",
                    creator="TEST",
                    data_fork=b"not empty",
                    created=common._MAC_EPOCH,
                    modified=common._MAC_EPOCH,
                )
            )
            with self.assertRaisesRegex(common.PackError, "non-empty data fork"):
                segments.read_container(path)

    def test_rejects_noncontiguous_segment_entries(self) -> None:
        extension = segments.LinkedSegment(
            2,
            b"\x4e\x75",
            (segments.ResolvedExport("Foo", "Foo", 4),),
        )
        code0, code1, code2 = segments.build_segmented_code_resources(
            runtime_payload(), 4 + common._RUNTIME_HEADER_SIZE, (extension,)
        )
        broken = bytearray(code2.data)
        struct.pack_into(">H", broken, 0, 0)
        fork = formats.build_resource_fork(
            (
                code0,
                code1,
                formats.Resource(b"CODE", 2, bytes(broken)),
                formats.build_size_resource(),
            )
        )
        with self.assertRaisesRegex(common.PackError, "header"):
            segments.verify_segmented_resource_fork(fork)


if __name__ == "__main__":
    unittest.main()
