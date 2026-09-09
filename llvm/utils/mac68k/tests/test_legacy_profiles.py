#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import json
import pathlib
import shutil
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "api"))

from mac68k_importer.cli import main as importer_main


class HistoricalConditionalProfileTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.clang = shutil.which("clang")
        cls.fixtures = ROOT / "tests" / "fixtures"
        cls.header = cls.fixtures / "HistoricalConditionalFixture.h"
        cls.profiles = ROOT / "api" / "import-profiles.json"

    def import_profile(self, profile: str) -> dict[str, object]:
        if self.clang is None:
            self.skipTest("clang is not installed")
        with tempfile.TemporaryDirectory() as directory:
            output = pathlib.Path(directory) / f"{profile}.json"
            status = importer_main(
                [
                    "import",
                    "--clang",
                    self.clang,
                    "--target=x86_64-unknown-linux-gnu",
                    "--sdk-root",
                    str(self.fixtures),
                    "--profiles",
                    str(self.profiles),
                    "--profile",
                    profile,
                    str(self.header),
                    "-o",
                    str(output),
                ]
            )
            self.assertEqual(status, 0)
            return json.loads(output.read_text(encoding="utf-8"))

    def test_system6_masks_historical_macros_and_selects_system6(self) -> None:
        document = self.import_profile("system6-m68000")
        routines = {
            item["name"]: item for item in document["declarations"]["routines"]
        }
        self.assertIn("System6Only", routines)
        self.assertNotIn("System7Only", routines)
        self.assertNotIn("System75Only", routines)
        self.assertEqual(
            len(routines["System6Only"]["abi"]["inline_words"]),
            7,
        )
        self.assertEqual(
            len(routines["TwelveWordTrap"]["abi"]["inline_words"]),
            12,
        )
        self.assertEqual(
            routines["TwelveWordTrap"]["abi"]["trap_words"],
            ["0xA9C8"],
        )

    def test_system7_selects_the_complete_ui_22_surface(self) -> None:
        document = self.import_profile("system7-m68000")
        routines = {
            item["name"]: item for item in document["declarations"]["routines"]
        }
        self.assertIn("System7Only", routines)
        self.assertIn("System75Only", routines)
        self.assertNotIn("System6Only", routines)
        self.assertEqual(
            len(routines["System7Only"]["abi"]["inline_words"]),
            7,
        )
        self.assertEqual(
            len(routines["TwelveWordTrap"]["abi"]["inline_words"]),
            12,
        )


if __name__ == "__main__":
    unittest.main()
