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

from mac68k_importer.sdk import (
    SDKImportResult,
    discover_headers,
    load_sdk_document,
    merge_header_documents,
    write_sdk_bundle,
)
from mac68k_importer.sdkgen import TypeResolver
from mac68k_importer.sdkgen_complete import generate_sdk, write_generated_sdk


def import_document(
    header: str,
    *,
    routines: list[dict[str, object]] | None = None,
    typedefs: list[dict[str, object]] | None = None,
) -> dict[str, object]:
    digest = (header.encode("utf-8").hex() + "0" * 64)[:64]
    return {
        "format": "llvm-mac68k-api-import",
        "schema_version": 1,
        "profile": {
            "id": "system7-m68000",
            "target": "m68k-apple-classic",
            "description": "test",
            "predefines": {},
        },
        "source": {
            "sdk_root_hint": "SDK",
            "requested_header": header,
            "requested_header_sha256": digest,
            "files": [{"path": header, "sha256": digest}],
        },
        "tool": {"name": "test"},
        "declarations": {
            "typedefs": typedefs or [],
            "records": [],
            "enums": [],
            "routines": routines or [],
        },
        "diagnostics": [],
    }


class SDKMergeTests(unittest.TestCase):
    def test_header_discovery_is_recursive_and_filtered(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            (root / "A.h").write_text("", encoding="utf-8")
            (root / "sub").mkdir()
            (root / "sub" / "B.h").write_text("", encoding="utf-8")
            (root / "skip.h").write_text("", encoding="utf-8")
            headers = discover_headers(
                root,
                header_roots=["."],
                include=["*.h", "**/*.h"],
                exclude=["skip.h"],
            )
        self.assertEqual(
            [path.relative_to(root).as_posix() for path in headers],
            ["A.h", "sub/B.h"],
        )

    def test_identical_routines_ignore_parameter_names(self) -> None:
        first = {
            "name": "Foo",
            "return_type": "SInt16",
            "parameters": [{"name": "value", "type": "SInt16"}],
            "calling_convention": "pascal",
            "abi": {"kind": "stack-trap", "trap_words": ["0xA000"]},
            "source": {"file": "A.h", "line": 1},
        }
        second = json.loads(json.dumps(first))
        second["parameters"][0]["name"] = "input"
        second["source"] = {"file": "B.h", "line": 3}
        merged = merge_header_documents(
            {
                "A.h": import_document("A.h", routines=[first]),
                "B.h": import_document("B.h", routines=[second]),
            },
            [],
        )
        self.assertEqual(len(merged["declarations"]["routines"]), 1)
        self.assertEqual(merged["conflicts"], [])
        self.assertEqual(
            len(merged["declarations"]["routines"][0]["origins"]), 2
        )

    def test_semantic_conflicts_remain_visible(self) -> None:
        first = {
            "name": "Foo",
            "return_type": "SInt16",
            "parameters": [],
            "calling_convention": "pascal",
            "abi": {"kind": "stack-trap", "trap_words": ["0xA000"]},
            "source": {"file": "A.h"},
        }
        second = json.loads(json.dumps(first))
        second["return_type"] = "SInt32"
        second["source"] = {"file": "B.h"}
        merged = merge_header_documents(
            {
                "A.h": import_document("A.h", routines=[first]),
                "B.h": import_document("B.h", routines=[second]),
            },
            [],
        )
        self.assertEqual(merged["coverage"]["conflicts"], 1)
        self.assertEqual(merged["conflicts"][0]["name"], "Foo")

    def test_bundle_and_generation_are_deterministic(self) -> None:
        typedefs = [
            {
                "name": "SInt16",
                "type": "signed short",
                "canonical_type": "short",
                "source": {"file": "Types.h"},
            },
            {
                "name": "Ptr",
                "type": "char *",
                "canonical_type": "char *",
                "source": {"file": "Types.h"},
            },
        ]
        routines = [
            {
                "name": "SysBeep",
                "return_type": "void",
                "parameters": [{"name": "duration", "type": "SInt16"}],
                "calling_convention": "pascal",
                "abi": {
                    "kind": "stack-trap",
                    "inline_words": ["0xA9C8"],
                    "trap_words": ["0xA9C8"],
                },
                "source": {"file": "Types.h"},
            },
            {
                "name": "NewPtr",
                "return_type": "Ptr",
                "parameters": [
                    {"name": "size", "type": "signed int", "register": "d0"}
                ],
                "calling_convention": "pascal",
                "abi": {
                    "kind": "register-trap",
                    "inline_words": ["0xA11E"],
                    "trap_words": ["0xA11E"],
                    "return_register": "a0",
                },
                "source": {"file": "Types.h"},
            },
        ]
        source = import_document("Types.h", routines=routines, typedefs=typedefs)
        merged = merge_header_documents({"Types.h": source}, [])
        result = SDKImportResult(merged, {"Types.h": source})
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            write_sdk_bundle(result, root / "import")
            loaded = load_sdk_document(root / "import")
            generated = generate_sdk(loaded)
            write_generated_sdk(generated, root / "generated")
            master = (root / "generated/include/MacToolbox.h").read_text(
                encoding="utf-8"
            )
            stubs = (root / "generated/runtime/toolbox_stubs.s").read_text(
                encoding="utf-8"
            )
        self.assertIn("typedef signed short SInt16;", master)
        self.assertIn("extern void SysBeep", master)
        self.assertIn('extern "C" {', master)
        self.assertIn(".short   0xA9C8", stubs)
        self.assertIn("move.w  10(%a6),-(%sp)", stubs)
        self.assertEqual(generated.manifest["bridges"]["generated"], 2)
        self.assertEqual(TypeResolver(loaded).resolve("SInt16").size, 2)


class SDKCLIIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.clang = shutil.which("clang")
        cls.fixtures = ROOT / "tests" / "fixtures"
        cls.profiles = ROOT / "api" / "import-profiles.json"
        cls.scope = ROOT / "api" / "sdk-scope.json"
        cls.tool = ROOT / "llvm-mac68k-sdk"

    def test_imports_fixture_sdk_in_one_command(self) -> None:
        if self.clang is None:
            self.skipTest("clang is not installed")
        with tempfile.TemporaryDirectory() as directory:
            output = pathlib.Path(directory) / "sdk"
            result = subprocess.run(
                [
                    sys.executable,
                    str(self.tool),
                    "import",
                    "--clang",
                    self.clang,
                    "--target=x86_64-unknown-linux-gnu",
                    "--sdk-root",
                    str(self.fixtures),
                    "--profiles",
                    str(self.profiles),
                    "--profile",
                    "system7-m68000",
                    "--scope",
                    str(self.scope),
                    "--include-glob",
                    "InterfaceFixture*.h",
                    "--allow-errors",
                    "-j",
                    "2",
                    "-o",
                    str(output),
                ],
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            document = load_sdk_document(output)
            generated_root = pathlib.Path(directory) / "generated"
            generate = subprocess.run(
                [
                    sys.executable,
                    str(self.tool),
                    "generate",
                    str(output),
                    "-o",
                    str(generated_root),
                ],
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                check=False,
            )
            self.assertEqual(generate.returncode, 0, generate.stderr)
            generated_header = (generated_root / "include/MacToolbox.h").read_text(
                encoding="utf-8"
            )
        self.assertGreaterEqual(document["coverage"]["imported_headers"], 2)
        routines = {
            item["name"] for item in document["declarations"]["routines"]
        }
        self.assertIn("NewPtr", routines)
        self.assertIn("ExtraTrap", routines)
        variables = {
            item["name"] for item in document["declarations"]["variables"]
        }
        self.assertIn("gExtraPointer", variables)
        macros = {
            item["name"]: item for item in document["declarations"]["macros"]
        }
        self.assertEqual(macros["kExtraInterfaceValue"]["replacement"], "0x1234")
        self.assertTrue(macros["ExtraAlias"]["function_like"])
        records = {
            item["name"]: item for item in document["declarations"]["records"]
        }
        bitfields = {
            field["name"]: field.get("bit_width")
            for field in records["ExtraBitRecord"]["fields"]
        }
        self.assertEqual(bitfields, {"active": 1, "mode": 3, "reserved": 12})
        self.assertIn("extern Ptr gExtraPointer;", generated_header)
        self.assertIn("#define kExtraInterfaceValue 0x1234", generated_header)
        self.assertIn("#define ExtraAlias(value) ExtraTrap(value)", generated_header)
        self.assertEqual(document["coverage"]["conflicts"], 0)


if __name__ == "__main__":
    unittest.main()
