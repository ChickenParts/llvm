#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import hashlib
import json
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
CATALOG_DIR = ROOT / "api" / "catalog.d"
REGISTER = re.compile(r"^[AD][0-7]$")
TRAP = re.compile(r"^0x[0-9A-F]{4}$")


class MemoryCatalogTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.index = json.loads((CATALOG_DIR / "Memory.index.json").read_text())
        cls.fragments = [
            json.loads((CATALOG_DIR / name).read_text())
            for name in cls.index["fragments"]
        ]
        cls.types = cls.fragments[0]["module"]
        cls.routines = [
            routine
            for fragment in cls.fragments[1:]
            for routine in fragment["routines"]
        ]
        cls.header_path = ROOT / cls.index["generated_header"]
        cls.header = cls.header_path.read_text(encoding="utf-8")

    def test_header_identity_is_recorded(self) -> None:
        digest = hashlib.sha256(self.header_path.read_bytes()).hexdigest()
        self.assertEqual(digest, self.index["generated_header_sha256"])

    def test_fragments_form_one_unique_module(self) -> None:
        self.assertEqual(self.types["id"], "Memory")
        self.assertTrue(all(item["module_id"] == "Memory" for item in self.fragments[1:]))
        names = [item["name"] for item in self.routines]
        self.assertEqual(len(names), len(set(names)))
        self.assertGreaterEqual(len(names), 30)

    def test_machine_locations_are_well_formed(self) -> None:
        for routine in self.routines:
            bridge = routine["bridge"]
            kind = bridge["kind"]
            if kind == "register-trap":
                self.assertRegex(bridge["trap_words"][0], TRAP)
                used: set[str] = set()
                for parameter in routine["parameters"]:
                    register = parameter["passing"]["register"]
                    self.assertRegex(register, REGISTER)
                    self.assertNotIn(register, used)
                    used.add(register)
                result = bridge.get("return_register")
                if routine["return_type"] != "void":
                    self.assertRegex(result, REGISTER)
            elif kind == "low-memory-read":
                self.assertIn(bridge["width"], {"word", "long"})
                self.assertGreaterEqual(bridge["address"], 0)
                self.assertLess(bridge["address"], 0x10000)
            else:
                self.fail(f"unexpected Memory bridge kind: {kind}")

    def test_generated_header_contains_catalogued_abi(self) -> None:
        for routine in self.routines:
            signature = f"{routine['return_type']} {routine['name']}("
            self.assertIn(signature, self.header)
            bridge = routine["bridge"]
            for word in bridge.get("trap_words", []):
                self.assertIn(f".short {word}", self.header)
            if bridge["kind"] == "low-memory-read":
                self.assertIn(f"0x{bridge['address']:04X}u", self.header)

    def test_key_allocator_primitives_are_present(self) -> None:
        by_name = {item["name"]: item for item in self.routines}
        self.assertEqual(by_name["NewPtr"]["bridge"]["return_register"], "A0")
        self.assertEqual(by_name["NewPtr"]["parameters"][0]["passing"]["register"], "D0")
        self.assertEqual(by_name["GetPtrSize"]["bridge"]["trap_words"], ["0xA021"])
        self.assertEqual(by_name["GetPtrSize"]["bridge"]["return_register"], "D0")
        self.assertEqual(by_name["DisposePtr"]["bridge"]["trap_words"], ["0xA01F"])
        self.assertEqual(by_name["MemError"]["bridge"]["address"], 0x0220)


if __name__ == "__main__":
    unittest.main()
