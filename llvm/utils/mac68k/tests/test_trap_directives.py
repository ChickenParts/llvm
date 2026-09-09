#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import os
import pathlib
import re
import shutil
import struct
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]


class TrapDirectiveTests(unittest.TestCase):
    def test_header_traps_assemble_to_exact_big_endian_words(self) -> None:
        mc = os.environ.get("LLVM_MC") or shutil.which("llvm-mc")
        objcopy = os.environ.get("LLVM_OBJCOPY") or shutil.which("llvm-objcopy")
        if not mc or not objcopy:
            self.skipTest("llvm-mc and llvm-objcopy are required")
        version = subprocess.run(
            [mc, "--version"], check=True, capture_output=True, text=True
        ).stdout
        if not re.search(r"^\s*m68k\s+-", version, re.MULTILINE):
            self.skipTest("llvm-mc has no M68k target")

        # Exercise the directives actually published in our headers. Both
        # spellings are collected so reintroducing .word fails assembly rather
        # than silently excluding those traps from the byte comparison.
        directives: list[str] = []
        expected = bytearray()
        for header in sorted((ROOT / "include").glob("*.h")):
            for match in re.finditer(
                r"\.(?:short|word)\s+(0x[0-9A-Fa-f]{4})\b",
                header.read_text(encoding="utf-8"),
            ):
                directives.append(match.group())
                expected.extend(struct.pack(">H", int(match.group(1), 16)))
        self.assertTrue(directives)

        with tempfile.TemporaryDirectory() as directory:
            obj = pathlib.Path(directory) / "traps.o"
            binary = pathlib.Path(directory) / "traps.bin"
            assembled = subprocess.run(
                [mc, "-triple=m68k-unknown-elf", "-filetype=obj", "-o", str(obj)],
                input=".text\n" + "\n".join(directives) + "\n",
                capture_output=True, text=True,
            )
            self.assertEqual(assembled.returncode, 0, assembled.stderr)
            subprocess.run(
                [objcopy, "-O", "binary", "--only-section=.text", str(obj), str(binary)],
                check=True, capture_output=True,
            )
            self.assertEqual(binary.read_bytes(), bytes(expected))


if __name__ == "__main__":
    unittest.main()
