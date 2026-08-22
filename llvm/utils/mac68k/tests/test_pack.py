#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===


from __future__ import annotations

import importlib.util
import os
import pathlib
import struct
import sys
import unittest
from unittest import mock

MODULE_PATH = pathlib.Path(__file__).resolve().parents[1] / "llvm_mac68k_pack.py"
sys.path.insert(0, str(MODULE_PATH.parent))
SPEC = importlib.util.spec_from_file_location("llvm_mac68k_pack", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
pack = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = pack
SPEC.loader.exec_module(pack)


def make_elf(*, relocation_type: int | None = None) -> bytes:
    code = b"\x4e\x71\x4e\x75"  # nop; rts
    shstr = b"\0.mac68k.code\0.rela.mac68k.code\0.shstrtab\0"
    code_name = shstr.index(b".mac68k.code")
    rela_name = shstr.index(b".rela.mac68k.code")
    shstr_name = shstr.index(b".shstrtab")

    ehdr_size = 52
    code_offset = ehdr_size
    cursor = code_offset + len(code)
    rela = b""
    rela_offset = cursor
    if relocation_type is not None:
        # Offset zero, symbol zero, selected M68k relocation, addend zero.
        rela = struct.pack(">IIi", 0, relocation_type, 0)
        cursor += len(rela)
    shstr_offset = cursor
    cursor += len(shstr)
    shoff = (cursor + 3) & ~3

    sections = [
        (0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
        (
            code_name,
            pack.SHT_PROGBITS,
            pack.SHF_ALLOC | pack.SHF_EXECINSTR,
            0x1000,
            code_offset,
            len(code),
            0,
            0,
            2,
            0,
        ),
    ]
    if relocation_type is not None:
        sections.append(
            (
                rela_name,
                pack.SHT_RELA,
                0,
                0,
                rela_offset,
                len(rela),
                0,
                1,
                4,
                12,
            )
        )
    shstr_index = len(sections)
    sections.append(
        (
            shstr_name,
            pack.SHT_STRTAB,
            0,
            0,
            shstr_offset,
            len(shstr),
            0,
            0,
            1,
            0,
        )
    )

    ident = bytearray(16)
    ident[:4] = b"\x7fELF"
    ident[4] = 1
    ident[5] = 2
    ident[6] = 1
    header = struct.pack(
        ">16sHHIIIIIHHHHHH",
        bytes(ident),
        pack.ET_EXEC,
        pack.EM_68K,
        1,
        0x1002,
        0,
        shoff,
        0,
        ehdr_size,
        0,
        0,
        40,
        len(sections),
        shstr_index,
    )

    result = bytearray(header)
    result += code
    result += rela
    result += shstr
    result += bytes(shoff - len(result))
    for section in sections:
        result += struct.pack(">IIIIIIIIII", *section)
    return bytes(result)


def read_resource_fork(data: bytes) -> dict[tuple[bytes, int], bytes]:
    data_offset, map_offset, data_length, map_length = struct.unpack_from(
        ">IIII", data, 0
    )
    assert data_offset == 0x100
    assert map_offset == data_offset + data_length
    assert len(data) == map_offset + map_length
    assert data[map_offset : map_offset + 16] == data[:16]

    type_offset, name_offset = struct.unpack_from(">HH", data, map_offset + 24)
    type_start = map_offset + type_offset
    type_count = struct.unpack_from(">H", data, type_start)[0] + 1
    resources: dict[tuple[bytes, int], bytes] = {}
    for index in range(type_count):
        resource_type, count_m1, reference_offset = struct.unpack_from(
            ">4sHH", data, type_start + 2 + index * 8
        )
        for reference_index in range(count_m1 + 1):
            ref = type_start + reference_offset + reference_index * 12
            resource_id, raw_name, attrs_and_offset = struct.unpack_from(
                ">hHI", data, ref
            )
            assert raw_name == 0xFFFF
            assert attrs_and_offset >> 24 == 0
            resource_offset = attrs_and_offset & 0xFFFFFF
            length = struct.unpack_from(">I", data, data_offset + resource_offset)[0]
            start = data_offset + resource_offset + 4
            resources[(resource_type, resource_id)] = data[start : start + length]
    assert map_offset + name_offset <= len(data)
    return resources


class ELFTests(unittest.TestCase):
    def test_extracts_single_segment_and_entry(self) -> None:
        elf = pack.ELF32M68k(make_elf(), source="test.elf")
        code, entry = elf.extract_code()
        self.assertEqual(code, b"\x4e\x71\x4e\x75")
        self.assertEqual(entry, 6)

    def test_accepts_pc_relative_relocation(self) -> None:
        elf = pack.ELF32M68k(
            make_elf(relocation_type=pack.R_68K_PC16), source="test.elf"
        )
        elf.extract_code()

    def test_rejects_absolute_relocation(self) -> None:
        elf = pack.ELF32M68k(make_elf(relocation_type=1), source="test.elf")
        with self.assertRaisesRegex(pack.PackError, "R_68K_32"):
            elf.extract_code()

    def test_rejects_non_m68k(self) -> None:
        data = bytearray(make_elf())
        struct.pack_into(">H", data, 18, 3)
        with self.assertRaisesRegex(pack.PackError, "EM_68K"):
            pack.ELF32M68k(bytes(data), source="bad.elf")


class FormatTests(unittest.TestCase):
    def test_code_resources_have_near_model_layout(self) -> None:
        code0, code1 = pack.build_code_resources(b"\x4e\x75", 4)
        self.assertEqual(len(code0.data), 24)
        self.assertEqual(
            struct.unpack_from(">IIII", code0.data),
            (40, 0, 8, 32),
        )
        self.assertEqual(
            struct.unpack_from(">HHHH", code0.data, 16),
            (4, 0x3F3C, 1, 0xA9F0),
        )
        self.assertEqual(code1.data, b"\0\0\0\1\x4e\x75")

    def test_resource_fork_round_trip(self) -> None:
        code0, code1 = pack.build_code_resources(b"\x4e\x75", 4)
        size = pack.build_size_resource(preferred_size=0x80000, minimum_size=0x20000)
        resource_fork = pack.build_resource_fork((size, code1, code0))
        resources = read_resource_fork(resource_fork)
        self.assertEqual(resources[(b"CODE", 0)], code0.data)
        self.assertEqual(resources[(b"CODE", 1)], code1.data)
        self.assertEqual(
            struct.unpack(">HII", resources[(b"SIZE", -1)]),
            (0, 0x80000, 0x20000),
        )

    def test_macbinary_header_and_crc(self) -> None:
        resource_fork = b"resource fork"
        output = pack.build_macbinary(
            resource_fork,
            name="Hello",
            creator="LLVM",
            created=pack._MAC_EPOCH,
            modified=pack._MAC_EPOCH,
        )
        self.assertEqual(output[0], 0)
        self.assertEqual(output[1], 5)
        self.assertEqual(output[2:7], b"Hello")
        self.assertEqual(output[65:69], b"APPL")
        self.assertEqual(output[69:73], b"LLVM")
        self.assertEqual(output[102:106], b"mBIN")
        self.assertEqual(output[122], 130)
        self.assertEqual(output[123], 129)
        self.assertEqual(
            struct.unpack_from(">H", output, 124)[0],
            pack.macbinary_crc(output[:124]),
        )
        self.assertEqual(struct.unpack_from(">I", output, 87)[0], len(resource_fork))
        self.assertEqual(output[128 : 128 + len(resource_fork)], resource_fork)
        self.assertEqual(len(output) % 128, 0)

    def test_end_to_end_package(self) -> None:
        elf = pack.ELF32M68k(make_elf(), source="test.elf")
        resource_fork, macbinary = pack.package_elf(
            elf,
            name="Hello",
            creator="LLVM",
            preferred_size=0x80000,
            minimum_size=0x20000,
            size_flags=0,
        )
        resources = read_resource_fork(resource_fork)
        self.assertEqual(set(resources), {(b"CODE", 0), (b"CODE", 1), (b"SIZE", -1)})
        self.assertEqual(macbinary[65:69], b"APPL")
        self.assertEqual(macbinary[128 : 128 + len(resource_fork)], resource_fork)

    def test_source_date_epoch_is_used_for_both_timestamps(self) -> None:
        with mock.patch.dict(os.environ, {"SOURCE_DATE_EPOCH": "946684800"}):
            timestamp = pack.source_date_epoch()
        self.assertIsNotNone(timestamp)
        elf = pack.ELF32M68k(make_elf(), source="test.elf")
        _resource_fork, macbinary = pack.package_elf(
            elf,
            name="Hello",
            creator="LLVM",
            preferred_size=0x80000,
            minimum_size=0x20000,
            size_flags=0,
            timestamp=timestamp,
        )
        created, modified = struct.unpack_from(">II", macbinary, 91)
        self.assertEqual(created, modified)
        self.assertEqual(created, pack._mac_time(timestamp))

    def test_invalid_source_date_epoch_is_diagnostic(self) -> None:
        with mock.patch.dict(os.environ, {"SOURCE_DATE_EPOCH": "yesterday"}):
            with self.assertRaisesRegex(pack.PackError, "SOURCE_DATE_EPOCH"):
                pack.source_date_epoch()


if __name__ == "__main__":
    unittest.main()
