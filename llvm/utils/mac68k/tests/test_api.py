#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import contextlib
import copy
import io
import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_api


class APICatalogTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.catalog_path = ROOT / "api" / "catalog.json"
        cls.catalog = mac68k_api.load_catalog(cls.catalog_path)

    def test_checked_in_outputs_are_deterministic(self) -> None:
        outputs = mac68k_api.render_outputs(self.catalog)
        mac68k_api.check_outputs(ROOT, outputs)

        with tempfile.TemporaryDirectory() as directory:
            generated_root = pathlib.Path(directory)
            mac68k_api.write_outputs(generated_root, outputs)
            for relative, expected in outputs.items():
                self.assertEqual(
                    (generated_root / relative).read_text(encoding="utf-8"),
                    expected,
                )

    def test_catalog_drives_headers_docs_and_conformance(self) -> None:
        outputs = mac68k_api.render_outputs(self.catalog)
        types = outputs[pathlib.Path("include/MacTypes.h")]
        traps = outputs[pathlib.Path("include/MacTraps.h")]
        docs = outputs[pathlib.Path("API_REFERENCE.md")]
        conformance = outputs[
            pathlib.Path("api/generated/abi_conformance.c")
        ]

        self.assertIn("typedef int16_t SInt16;", types)
        self.assertIn("typedef const UInt8 *ConstStringPtr;", types)
        self.assertIn("typedef ConstStringPtr ConstStr255Param;", types)
        self.assertLess(
            types.index("typedef const UInt8 *ConstStringPtr;"),
            types.index("typedef ConstStringPtr ConstStr255Param;"),
        )
        self.assertIn(".short 0xA9C8", traps)
        self.assertIn("void SysBeep(SInt16 duration)", traps)
        self.assertIn("Inside Macintosh", docs)
        self.assertIn("system name `ExitToShell`", docs)
        self.assertIn("offsetof(Rect, right) == 6", conformance)

    def test_rejects_unknown_reference(self) -> None:
        catalog = copy.deepcopy(self.catalog)
        catalog["modules"][0]["references"].append("missing-volume")
        with self.assertRaisesRegex(
            mac68k_api.CatalogError, "unknown source"
        ):
            mac68k_api.validate_catalog(catalog)

    def test_rejects_duplicate_type_name(self) -> None:
        catalog = copy.deepcopy(self.catalog)
        duplicate = copy.deepcopy(
            catalog["modules"][0]["integer_types"][0]
        )
        duplicate["id"] = "duplicate-i8"
        catalog["modules"][0]["integer_types"].append(duplicate)
        with self.assertRaisesRegex(
            mac68k_api.CatalogError, "duplicate type name"
        ):
            mac68k_api.validate_catalog(catalog)

    def test_rejects_incorrect_push_width(self) -> None:
        catalog = copy.deepcopy(self.catalog)
        catalog["modules"][1]["routines"][0]["parameters"][0][
            "push"
        ] = "long"
        with self.assertRaisesRegex(
            mac68k_api.CatalogError, "push width disagrees"
        ):
            mac68k_api.validate_catalog(catalog)

    def test_rejects_layout_drift(self) -> None:
        catalog = copy.deepcopy(self.catalog)
        catalog["modules"][0]["records"][1]["fields"][3]["offset"] = 8
        with self.assertRaisesRegex(
            mac68k_api.CatalogError, "extends beyond"
        ):
            mac68k_api.validate_catalog(catalog)

    def test_stale_output_is_diagnosed(self) -> None:
        outputs = mac68k_api.render_outputs(self.catalog)
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            mac68k_api.write_outputs(root, outputs)
            stale = root / "API_REFERENCE.md"
            stale.write_text("stale\n", encoding="utf-8")
            diagnostics = io.StringIO()
            with contextlib.redirect_stderr(diagnostics):
                with self.assertRaisesRegex(
                    mac68k_api.CatalogError,
                    "generated API outputs are stale",
                ):
                    mac68k_api.check_outputs(root, outputs)
            self.assertIn("--- API_REFERENCE.md", diagnostics.getvalue())


if __name__ == "__main__":
    unittest.main()
