#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import copy
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
IMPORTER_DIR = HERE.parent
sys.path.insert(0, str(IMPORTER_DIR))

import mac68k_api_import as importer


HEADER = r'''
/* This comment and its wording must never appear in normalized output. */
#define pascal __attribute__((m68k_rtd))
#define ONEWORDINLINE(a) __attribute__((annotate("mac68k.inline:" #a)))
#define TWOWORDINLINE(a,b) __attribute__((annotate("mac68k.inline:" #a "," #b)))

typedef signed long Size;
typedef char *Ptr;

typedef struct Point {
  short v;
  short h;
} Point;

typedef pascal long (*GrowZoneProcPtr)(Size cbNeeded);

enum {
  maxSize = 0x800000,
  kPageInMemory = 0
};

#pragma parameter __A0 NewPtr(__D0)
extern pascal Ptr NewPtr(Size byteCount) ONEWORDINLINE(0xA11E);

#pragma parameter __D0 GetPtrSize(__A0)
extern pascal Size GetPtrSize(Ptr pointer) ONEWORDINLINE(0xA021);

extern pascal Ptr GetApplLimit(void) TWOWORDINLINE(0x2EB8, 0x0130);
'''


class ImporterTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.clang = shutil.which("clang")
        if cls.clang is None:
            raise unittest.SkipTest("clang is not available")

    def import_fixture(self) -> dict:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            header = root / "Memory.h"
            header.write_text(HEADER, encoding="utf-8")
            return importer.import_header(
                header,
                clang=self.clang,
                target="m68k-unknown-elf",
                profile=importer.PROFILES["system7-m68000"],
                include_dirs=[],
                defines=[],
                clang_args=[],
            )

    def test_imports_semantic_facts(self) -> None:
        document = self.import_fixture()
        text = importer.render_document(document)
        self.assertNotIn("wording must never appear", text)
        self.assertEqual(document["format"], importer.FORMAT)
        self.assertEqual(document["source"]["header"], "Memory.h")

        items = {
            (item["kind"], item["name"]): item
            for item in document["declarations"]
        }
        point = items[("record", "Point")]
        self.assertEqual(point["size"], 4)
        self.assertEqual(point["alignment"], 2)
        self.assertEqual(
            [
                (field["name"], field["offset"])
                for field in point["fields"]
            ],
            [("v", 0), ("h", 2)],
        )

        callback = items[("callback", "GrowZoneProcPtr")]
        self.assertEqual(callback["calling_convention"], "pascal")
        self.assertEqual(callback["return_type"], "long")
        self.assertEqual(callback["parameters"], [{"type": "Size"}])

        new_ptr = items[("function", "NewPtr")]
        self.assertEqual(new_ptr["calling_convention"], "pascal")
        self.assertEqual(
            new_ptr["register_abi"],
            {"parameters": ["D0"], "result": "A0"},
        )
        self.assertEqual(new_ptr["dispatch"]["words"], ["0xA11E"])
        self.assertEqual(new_ptr["dispatch"]["trap_word"], "0xA11E")

        get_limit = items[("function", "GetApplLimit")]
        self.assertEqual(
            get_limit["dispatch"]["words"], ["0x2EB8", "0x0130"]
        )
        self.assertNotIn("trap_word", get_limit["dispatch"])

        self.assertEqual(items[("constant", "maxSize")]["value"], 0x800000)
        self.assertEqual(
            document["declarations"],
            sorted(
                document["declarations"],
                key=lambda item: (item["kind"], item["name"]),
            ),
        )

    def test_output_is_deterministic(self) -> None:
        first = importer.render_document(self.import_fixture())
        second = importer.render_document(self.import_fixture())
        self.assertEqual(first, second)

    def test_cli_import_validate_and_compare(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            header = root / "Memory.h"
            first = root / "first.json"
            second = root / "second.json"
            difference = root / "difference.json"
            header.write_text(HEADER, encoding="utf-8")
            command = [
                sys.executable,
                str(IMPORTER_DIR / "mac68k_api_import.py"),
                "import",
                str(header),
                "--clang",
                self.clang,
                "--target",
                "m68k-unknown-elf",
                "-o",
                str(first),
            ]
            subprocess.run(command, check=True)
            subprocess.run(
                [
                    sys.executable,
                    str(IMPORTER_DIR / "mac68k_api_import.py"),
                    "validate",
                    str(first),
                ],
                check=True,
            )
            document = json.loads(first.read_text(encoding="utf-8"))
            document["declarations"] = [
                item
                for item in document["declarations"]
                if item["name"] != "maxSize"
            ]
            second.write_text(
                importer.render_document(document), encoding="utf-8"
            )
            subprocess.run(
                [
                    sys.executable,
                    str(IMPORTER_DIR / "mac68k_api_import.py"),
                    "compare",
                    str(first),
                    str(second),
                    "-o",
                    str(difference),
                ],
                check=True,
            )
            diff = json.loads(difference.read_text(encoding="utf-8"))
            self.assertEqual(
                [item["name"] for item in diff["removed"]], ["maxSize"]
            )

    def test_validation_rejects_register_mismatch(self) -> None:
        document = self.import_fixture()
        broken = copy.deepcopy(document)
        function = next(
            item
            for item in broken["declarations"]
            if item["kind"] == "function" and item["name"] == "NewPtr"
        )
        function["register_abi"]["parameters"] = []
        with self.assertRaisesRegex(
            importer.ImportFailure, "parameter count mismatch"
        ):
            importer.validate_import(broken)

    def test_compare_reports_changed_signature(self) -> None:
        original = self.import_fixture()
        modified = copy.deepcopy(original)
        function = next(
            item
            for item in modified["declarations"]
            if item["kind"] == "function" and item["name"] == "GetPtrSize"
        )
        function["return_type"] = "unsigned long"
        difference = importer.compare_documents(original, modified)
        self.assertEqual(len(difference["changed"]), 1)
        self.assertEqual(difference["changed"][0]["name"], "GetPtrSize")


if __name__ == "__main__":
    unittest.main()
