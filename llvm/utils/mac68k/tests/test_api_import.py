#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "api"))

from mac68k_importer.ast import annotation_map, parse_record_layouts
from mac68k_importer.common import compare_documents, validate_import_document
from mac68k_importer.source import parse_register_pragmas


class SourceParserTests(unittest.TestCase):
    def test_register_pragmas_keep_physical_locations(self) -> None:
        source = '''# 1 "/sdk/Memory.h"\n#pragma parameter __A0 NewPtr(__D0)\n#pragma parameter DisposePtr(__A0)\n'''
        values, diagnostics = parse_register_pragmas(source)
        self.assertEqual(diagnostics, [])
        self.assertEqual(values["NewPtr"].return_register, "a0")
        self.assertEqual(values["NewPtr"].parameter_registers, ("d0",))
        self.assertIsNone(values["DisposePtr"].return_register)
        self.assertEqual(values["DisposePtr"].parameter_registers, ("a0",))

    def test_text_ast_annotations_are_recovered(self) -> None:
        text = '''|-FunctionDecl 0x1 <x> NewPtr 'Ptr (SInt32)' extern
| |-ParmVarDecl 0x2 <x> byteCount 'SInt32'
| |-AnnotateAttr 0x3 <x> "mac68k.callconv:pascal"
| `-AnnotateAttr 0x4 <x> "mac68k.inline:0xA11E"
`-FunctionDecl 0x5 <x> Other 'void (void)' extern
'''
        self.assertEqual(
            annotation_map(text)["NewPtr"],
            ["mac68k.callconv:pascal", "mac68k.inline:0xA11E"],
        )

    def test_record_layout_parser(self) -> None:
        text = '''*** Dumping AST Record Layout
         0 | struct Point
         0 |   short v
         2 |   short h
           | [sizeof=4, dsize=4, align=2,
'''
        layout = parse_record_layouts(text)["Point"]
        self.assertEqual(layout["size"], 4)
        self.assertEqual(layout["alignment"], 2)
        self.assertEqual(layout["field_offsets"], {"v": 0, "h": 2})


class ImportIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.clang = shutil.which("clang")
        cls.fixture = ROOT / "tests" / "fixtures" / "InterfaceFixture.h"
        cls.profiles = ROOT / "api" / "import-profiles.json"

    def test_fixture_import(self) -> None:
        if self.clang is None:
            self.skipTest("clang is not installed")
        with tempfile.TemporaryDirectory() as directory:
            output = pathlib.Path(directory) / "fixture.json"
            result = subprocess.run(
                [
                    str(ROOT / "api" / "llvm-mac68k-import"),
                    "import",
                    "--clang",
                    self.clang,
                    "--target=x86_64-unknown-linux-gnu",
                    "--sdk-root",
                    str(self.fixture.parent),
                    "--profiles",
                    str(self.profiles),
                    "--profile",
                    "system7-m68000",
                    str(self.fixture),
                    "-o",
                    str(output),
                ],
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            document = json.loads(output.read_text(encoding="utf-8"))
        validate_import_document(document)
        routines = {item["name"]: item for item in document["declarations"]["routines"]}
        self.assertEqual(routines["NewPtr"]["parameters"][0]["register"], "d0")
        self.assertEqual(routines["NewPtr"]["abi"]["return_register"], "a0")
        self.assertEqual(routines["NewPtr"]["abi"]["trap_words"], ["0xA11E"])
        self.assertEqual(routines["DisposePtr"]["abi"]["kind"], "register-trap")
        self.assertEqual(routines["SysBeep"]["abi"]["kind"], "stack-trap")
        self.assertEqual(routines["TempDispatch"]["abi"]["selector"], "0x001D")
        self.assertEqual(routines["TempDispatch"]["abi"]["trap_words"], ["0xA88F"])
        self.assertEqual(routines["ExternalHelper"]["abi"]["kind"], "external")
        records = {item["name"]: item for item in document["declarations"]["records"]}
        self.assertEqual(records["Point"]["fields"][1]["name"], "h")
        typedefs = {item["name"]: item for item in document["declarations"]["typedefs"]}
        self.assertEqual(typedefs["GrowZoneProcPtr"]["kind"], "callback")
        self.assertEqual(typedefs["GrowZoneProcPtr"]["calling_convention"], "pascal")
        self.assertTrue(any(item.get("anonymous") for item in document["declarations"]["enums"]))
        self.assertEqual(document["source"]["requested_header"], "InterfaceFixture.h")
        self.assertNotIn("comments", json.dumps(document))

    def test_compare_is_order_independent(self) -> None:
        base = {
            "format": "llvm-mac68k-api-import",
            "schema_version": 1,
            "profile": {"id": "test"},
            "declarations": {
                "typedefs": [{"name": "B"}, {"name": "A"}],
                "records": [],
                "enums": [],
                "routines": [],
            },
            "diagnostics": [],
        }
        other = json.loads(json.dumps(base))
        other["declarations"]["typedefs"].reverse()
        other["declarations"]["typedefs"][0]["source"] = {"file": "other.h", "line": 99}
        diff = compare_documents(base, other)
        self.assertTrue(diff["equal"])


if __name__ == "__main__":
    unittest.main()
