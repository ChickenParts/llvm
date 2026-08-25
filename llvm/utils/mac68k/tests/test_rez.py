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

from mac68k_common import PackError
from mac68k_formats import Resource
from mac68k_resources import parse_resource_fork
import mac68k_rez as rez


class RezTests(unittest.TestCase):
    def test_compile_raw_data_and_attributes(self) -> None:
        resources = rez.parse_source(
            r'''
            // canonical raw resource
            data 'MENU' (128, "File", preload, locked,
                         attributes(0x01)) {
                $"00 01_ab CD"
                "Hi\x00"
            };
            # signed resource IDs are accepted
            data 'SIZE' (-1, sysheap, purgeable) { $"FEED" };
            ''',
            source="input.r",
        )
        self.assertEqual(
            resources,
            (
                Resource(
                    b"MENU",
                    128,
                    b"\x00\x01\xab\xcdHi\x00",
                    attributes=0x15,
                    name=b"File",
                ),
                Resource(
                    b"SIZE", -1, b"\xfe\xed", attributes=0x60
                ),
            ),
        )

    def test_macroman_and_escape_round_trip(self) -> None:
        original = (
            Resource(
                b"STR ",
                129,
                bytes(range(256)),
                attributes=0x7F,
                name=b'Name "\\\x8e',
            ),
        )
        source = rez.decompile_resources(original)
        parsed = rez.parse_source(source, source="roundtrip.r")
        self.assertEqual(parsed, original)
        self.assertIn("attributes(0x01)", source)
        self.assertIn("sysheap", source)
        self.assertIn("\\x8E", source)

    def test_resource_fork_round_trip_is_deterministic(self) -> None:
        source = """
        data 'STR ' (128, "Greeting", purgeable) { "Hello" };
        data 'ICON' (128) {
            $"0123456789ABCDEF0123456789ABCDEF"
            $"00112233445566778899AABBCCDDEEFF"
        };
        """
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            first = root / "first.r"
            second = root / "second.r"
            first.write_text(source, encoding="utf-8")
            second.write_text(
                rez.decompile_resource_fork(
                    rez.compile_sources((first,))
                ),
                encoding="utf-8",
            )
            one = rez.compile_sources((first,))
            two = rez.compile_sources((second,))
        self.assertEqual(one, two)
        self.assertEqual(len(parse_resource_fork(one)), 2)

    def test_multiple_files_and_cli(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            one = root / "one.r"
            two = root / "two.r"
            fork = root / "Resources.rsrc"
            output = root / "Resources.r"
            one.write_text(
                "data 'STR ' (128) { \"One\" };",
                encoding="utf-8",
            )
            two.write_text(
                "data 'STR ' (129) { \"Two\" };",
                encoding="utf-8",
            )
            self.assertEqual(
                rez.main(
                    [
                        "compile",
                        str(one),
                        str(two),
                        "-o",
                        str(fork),
                    ]
                ),
                0,
            )
            self.assertEqual(
                rez.main(
                    [
                        "decompile",
                        str(fork),
                        "-o",
                        str(output),
                    ]
                ),
                0,
            )
            rebuilt = root / "Rebuilt.rsrc"
            self.assertEqual(
                rez.main(
                    [
                        "compile",
                        str(output),
                        "-o",
                        str(rebuilt),
                    ]
                ),
                0,
            )
            self.assertEqual(fork.read_bytes(), rebuilt.read_bytes())

    def test_comments_and_line_continuation(self) -> None:
        resources = rez.parse_source(
            """
            /* block */ data 'TEXT' (1) {
                "first\\
second" // line continuation
                $"00_11"
            };
            """
        )
        self.assertEqual(
            resources[0].data, b"firstsecond\x00\x11"
        )

    def test_rejects_bad_source(self) -> None:
        cases = (
            ("", "empty"),
            ("data", "expected"),
            ("data 'BAD' (1) { $\"00\" };", "exactly four"),
            ("data 'TEST' (1) { $\"0\" };", "odd"),
            ("data 'TEST' (1, mystery) { };", "unknown"),
            ("data 'TEST' (40000) { };", "signed word"),
            (
                "data 'TEST' (1) { }; data 'TEST' (1) { };",
                "duplicate",
            ),
            ("/*", "unterminated"),
        )
        for source, message in cases:
            with self.subTest(source=source):
                with self.assertRaisesRegex(PackError, message):
                    rez.parse_source(source, source="bad.r")

    def test_rejects_duplicate_across_files(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            paths = (root / "one.r", root / "two.r")
            for path in paths:
                path.write_text(
                    "data 'DUPL' (1) { };", encoding="utf-8"
                )
            with self.assertRaisesRegex(PackError, "across"):
                rez.compile_sources(paths)


if __name__ == "__main__":
    unittest.main()
