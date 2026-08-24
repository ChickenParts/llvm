#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import importlib.util
import pathlib
import struct
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))


def load(name: str, filename: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / filename)
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


pack = load("llvm_mac68k_pack", "llvm_mac68k_pack.py")
verify = load("mac68k_verify", "mac68k_verify.py")


def make_elf(relocation: int | None = None, *, symbol_section: int = 1) -> bytes:
    image = b"\x4e\x71\x4e\x75\x00\x00\x00\x02"
    names = [".mac68k.image", ".rela.mac68k.image", ".symtab", ".strtab", ".shstrtab"]
    shstr = b"\0" + b"\0".join(name.encode() for name in names) + b"\0"
    shname = {name: shstr.index(name.encode()) for name in names}
    strtab = b"\0target\0"
    symtab = struct.pack(">IIIBBH", 0, 0, 0, 0, 0, 0) + struct.pack(
        ">IIIBBH", 1, 2, 0, pack.STT_SECTION, 0, symbol_section
    )
    rela = b"" if relocation is None else struct.pack(">IIi", 4, (1 << 8) | relocation, 0)
    payloads = [image, rela, symtab, strtab, shstr]
    offsets = []
    cursor = 52
    for payload in payloads:
        offsets.append(cursor)
        cursor += len(payload)
    shoff = (cursor + 3) & ~3
    sections = [
        (0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
        (shname[names[0]], pack.SHT_PROGBITS, pack.SHF_ALLOC | pack.SHF_EXECINSTR | pack.SHF_WRITE, 0, offsets[0], len(image), 0, 0, 2, 0),
        (shname[names[1]], pack.SHT_RELA, 0, 0, offsets[1], len(rela), 3, 1, 4, 12),
        (shname[names[2]], pack.SHT_SYMTAB, 0, 0, offsets[2], len(symtab), 4, 1, 4, 16),
        (shname[names[3]], pack.SHT_STRTAB, 0, 0, offsets[3], len(strtab), 0, 0, 1, 0),
        (shname[names[4]], pack.SHT_STRTAB, 0, 0, offsets[4], len(shstr), 0, 0, 1, 0),
    ]
    ident = b"\x7fELF\x01\x02\x01" + bytes(9)
    result = bytearray(struct.pack(
        ">16sHHIIIIIHHHHHH", ident, pack.ET_EXEC, pack.EM_68K, 1, 2, 0,
        shoff, 0, 52, 0, 0, 40, len(sections), 5
    ))
    for payload in payloads:
        result += payload
    result += bytes(shoff - len(result))
    for section in sections:
        result += struct.pack(">IIIIIIIIII", *section)
    return bytes(result)


class RuntimeTests(unittest.TestCase):
    def test_internal_longword_becomes_rebase(self) -> None:
        elf = pack.ELF32M68k(make_elf(pack.R_68K_32), source="test.elf")
        image, entry, rebases = elf.extract_runtime_image()
        self.assertEqual((image, entry, rebases), (b"\x4e\x71\x4e\x75\0\0\0\2", 2, (4,)))

    def test_pc_relative_relocation_needs_no_rebase(self) -> None:
        elf = pack.ELF32M68k(make_elf(pack.R_68K_PC16), source="test.elf")
        self.assertEqual(elf.extract_runtime_image()[2], ())

    def test_rejects_unsupported_absolute_relocation(self) -> None:
        elf = pack.ELF32M68k(make_elf(pack.R_68K_16), source="test.elf")
        with self.assertRaisesRegex(pack.PackError, "R_68K_16"):
            elf.extract_runtime_image()

    def test_rejects_undefined_longword(self) -> None:
        elf = pack.ELF32M68k(make_elf(pack.R_68K_32, symbol_section=pack.SHN_UNDEF), source="test.elf")
        with self.assertRaisesRegex(pack.PackError, "undefined symbol"):
            elf.extract_runtime_image()

    def test_runtime_header_and_table(self) -> None:
        runtime = pack.build_runtime_image(b"abcdefgh", (4,))
        magic, version, image_size, table_offset, count = pack._RUNTIME_HEADER.unpack_from(runtime)
        self.assertEqual((magic, version, count), (pack._RUNTIME_MAGIC, 1, 1))
        self.assertEqual((image_size, table_offset), (pack._RUNTIME_HEADER_SIZE + 8,) * 2)
        self.assertEqual(struct.unpack_from(">H", runtime, table_offset)[0], 24)

    def test_end_to_end_package_and_verify(self) -> None:
        elf = pack.ELF32M68k(make_elf(pack.R_68K_32), source="test.elf")
        resource_fork, macbinary = pack.package_elf(
            elf, name="Hello", creator="LLVM", preferred_size=0x80000,
            minimum_size=0x20000, size_flags=0, timestamp=pack._MAC_EPOCH
        )
        resources = verify.parse_resources(resource_fork)
        self.assertEqual(set(resources), {(b"CODE", 0), (b"CODE", 1), (b"SIZE", -1)})
        self.assertEqual(verify.verify_runtime(resources[(b"CODE", 1)])[1], 1)
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory) / "Hello.bin"
            path.write_bytes(macbinary)
            self.assertIn("1 load-time rebases", verify.verify(path))

    def test_macbinary_crc_is_checked(self) -> None:
        output = bytearray(pack.build_macbinary(
            b"fork", name="Hello", creator="LLVM",
            created=pack._MAC_EPOCH, modified=pack._MAC_EPOCH
        ))
        output[69] ^= 1
        with self.assertRaisesRegex(pack.PackError, "CRC"):
            verify.extract_resource_fork(bytes(output))


if __name__ == "__main__":
    unittest.main()
