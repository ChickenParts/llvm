#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import copy
import dataclasses
import importlib.util
import json
import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODULEGEN_PATH = ROOT / "api" / "modulegen.py"
SPEC = importlib.util.spec_from_file_location("mac68k_modulegen_cli", MODULEGEN_PATH)
assert SPEC is not None and SPEC.loader is not None
modulegen = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = modulegen
SPEC.loader.exec_module(modulegen)


class QuickDrawCatalogTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.loaded = modulegen.load_module(ROOT, "Quickdraw")
        cls.outputs = modulegen.render_outputs(cls.loaded)

    def test_checked_in_outputs_are_deterministic(self) -> None:
        modulegen.check_outputs(self.loaded, self.outputs)
        with tempfile.TemporaryDirectory() as directory:
            generated = dataclasses.replace(self.loaded, root=pathlib.Path(directory))
            modulegen.write_outputs(generated, self.outputs)
            for relative, expected in self.outputs.items():
                self.assertEqual((generated.root / relative).read_text(encoding="utf-8"), expected)

    def test_foundational_types_and_layouts_are_generated(self) -> None:
        header = self.outputs[pathlib.Path("include/Quickdraw.h")]
        self.assertIn("typedef struct GrafPort GrafPort;", header)
        self.assertIn("typedef UInt8 PatternBytes[8];", header)
        self.assertIn("typedef struct BitMap {", header)
        self.assertIn("typedef RgnPtr *RgnHandle;", header)
        self.assertIn('sizeof(BitMap) == 14', header)
        self.assertIn('offsetof(BitMap, bounds) == 6', header)
        self.assertIn('sizeof(Cursor) == 68', header)
        self.assertIn('offsetof(Region, rgnBBox) == 2', header)

    def test_abi_manifest_records_every_type_kind(self) -> None:
        manifest = json.loads(
            self.outputs[pathlib.Path("api/generated/Quickdraw.abi.json")]
        )
        kinds = {item["kind"] for item in manifest["types"]}
        self.assertTrue({"opaque_record", "alias", "pointer_type", "array_type", "record"} <= kinds)
        self.assertNotIn("summary", json.dumps(manifest))

    def test_rejects_overlapping_record_fields(self) -> None:
        module = copy.deepcopy(self.loaded.module)
        bitmap = next(item for item in module["records"] if item["name"] == "BitMap")
        bitmap["fields"][2]["offset"] = 4
        loaded = dataclasses.replace(self.loaded, module=module)
        with self.assertRaisesRegex(modulegen.ModuleError, "overlaps"):
            modulegen.validate_module(loaded)

    def test_rejects_bad_pointer_layout(self) -> None:
        module = copy.deepcopy(self.loaded.module)
        rgn_handle = next(item for item in module["pointer_types"]
                          if item["name"] == "RgnHandle")
        rgn_handle["alignment"] = 4
        loaded = dataclasses.replace(self.loaded, module=module)
        with self.assertRaisesRegex(modulegen.ModuleError, "pointer layout"):
            modulegen.validate_module(loaded)


if __name__ == "__main__":
    unittest.main()
