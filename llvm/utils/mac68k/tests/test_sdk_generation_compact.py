#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "api"))

from mac68k_importer.c_declarator import render_declarator, type_shape
from mac68k_importer.common import ImportFailure
from mac68k_importer.declaration_order import plan_declarations
from mac68k_importer.sdkgen_complete import generate_sdk, write_generated_sdk


def document() -> dict[str, object]:
    typedefs = [
        {"name": "UInt32", "type": "unsigned long", "canonical_type": "unsigned long"},
        {"name": "Mode", "type": "enum Mode", "canonical_type": "enum Mode"},
        {"name": "Node", "type": "struct Node", "canonical_type": "struct Node"},
        {"name": "Value", "type": "struct Value", "canonical_type": "struct Value"},
        {"name": "ValueArray", "type": "Value [2]", "canonical_type": "struct Value [2]"},
        {
            "name": "CallbackArray",
            "type": "void (*[2])(Value *)",
            "canonical_type": "void (*[2])(struct Value *)",
        },
        {"name": "Consumer", "type": "struct Consumer", "canonical_type": "struct Consumer"},
        {
            "name": "QDGlobals",
            "type": "struct QDGlobals",
            "canonical_type": "struct QDGlobals",
        },
    ]
    records = [
        {
            "name": "Consumer",
            "tag": "struct",
            "fields": [
                {"name": "values", "type": "ValueArray"},
                {"name": "callbacks", "type": "CallbackArray"},
                {"name": "node", "type": "Node *"},
                {"name": "mode", "type": "Mode"},
            ],
        },
        {"name": "Node", "tag": "struct", "fields": [{"name": "next", "type": "Node *"}]},
        {"name": "Value", "tag": "struct", "fields": [{"name": "raw", "type": "UInt32"}]},
        {
            "name": "QDGlobals",
            "tag": "struct",
            "size": 206,
            "alignment": 2,
            "fields": [
                {"name": "privateWords", "type": "unsigned short [103]"}
            ],
        },
    ]
    enums = [{"name": "Mode", "constants": [{"name": "kModeZero", "value": 0}]}]
    routines = [
        {
            "name": "UseConsumer",
            "return_type": "void",
            "parameters": [{"name": "consumer", "type": "Consumer *"}],
            "calling_convention": "c",
            "abi": {"kind": "external"},
        }
    ]
    declarations = {
        "typedefs": typedefs,
        "records": records,
        "enums": enums,
        "routines": routines,
        "variables": [
            {"name": "gConsumer", "type": "Consumer *"},
            {
                "name": "qd",
                "type": "QDGlobals",
                "canonical_type": "struct QDGlobals",
            },
        ],
        "macros": [],
    }
    counts = {name: len(values) for name, values in declarations.items()}
    return {
        "format": "llvm-mac68k-sdk-import",
        "schema_version": 1,
        "profile": {
            "id": "system7-m68000",
            "target": "m68k-apple-classic",
            "description": "generation fixture",
            "predefines": {},
        },
        "source": {"aggregate_sha256": "a" * 64, "files": []},
        "headers": [
            {
                "path": "Types.h",
                "sha256": "b" * 64,
                "included_files": 1,
                "declarations": counts,
                "diagnostics": {"errors": 0, "warnings": 0},
            }
        ],
        "failed_headers": [],
        "declarations": declarations,
        "conflicts": [],
        "diagnostics": [],
        "coverage": {
            "requested_headers": 1,
            "imported_headers": 1,
            "failed_headers": 0,
            "source_files": 1,
            "declarations": counts,
            "routine_abi_kinds": {"external": 1},
            "conflicts": 0,
            "error_diagnostics": 0,
            "warning_diagnostics": 0,
        },
        "tool": {},
    }


class GenerationTests(unittest.TestCase):
    def test_nested_declarators_and_shapes(self) -> None:
        self.assertEqual(render_declarator("Foo *[4]", "values"), "Foo *values[4]")
        self.assertEqual(render_declarator("Foo (*)[4]", "value"), "Foo (*value)[4]")
        self.assertEqual(
            render_declarator("Foo (*[4])(Bar)", "callbacks"),
            "Foo (*callbacks[4])(Bar)",
        )
        self.assertEqual(type_shape("Foo *[4]").constructors, ("pointer", "array"))
        self.assertEqual(type_shape("Foo (*)[4]").constructors, ("array", "pointer"))

    def test_dependency_plan_and_cycle_reporting(self) -> None:
        declarations = document()["declarations"]
        assert isinstance(declarations, dict)
        plan = plan_declarations(declarations["typedefs"], declarations["records"])
        self.assertEqual(plan.unresolved, ())
        labels = [item.key.label for item in plan.ordered]
        self.assertLess(labels.index("record:Value"), labels.index("typedef:ValueArray"))
        self.assertLess(labels.index("typedef:Node"), labels.index("record:Node"))
        cycle = plan_declarations(
            [{"name": "A", "type": "B"}, {"name": "B", "type": "A"}], []
        )
        self.assertEqual([item.key.label for item in cycle.unresolved], ["typedef:A", "typedef:B"])

    def test_generated_header_is_semantic_and_compilable(self) -> None:
        generated = generate_sdk(document())
        header = generated.files[pathlib.Path("include/MacToolbox.h")]
        self.assertLess(header.index("enum Mode {"), header.index("typedef enum Mode Mode;"))
        self.assertLess(header.index("struct Value {"), header.index("typedef Value ValueArray[2];"))
        self.assertIn("typedef void (*CallbackArray[2])(Value *);", header)
        self.assertIn("extern Consumer *gConsumer;", header)
        self.assertIn("extern QDGlobals qd;", header)

        compilers = [("c", shutil.which("clang"), "c11"), ("c++", shutil.which("clang++"), "c++17")]
        if any(compiler is None for _, compiler, _ in compilers):
            self.skipTest("clang and clang++ are required")
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            write_generated_sdk(generated, root / "sdk")
            source = root / "all.c"
            source.write_text('#include "MacToolbox.h"\n#include "Types.h"\n', encoding="utf-8")
            for language, compiler, standard in compilers:
                assert compiler is not None
                completed = subprocess.run(
                    [
                        compiler,
                        f"-std={standard}",
                        "-D__m68k__=1",
                        f"-I{root / 'sdk/include'}",
                        "-x",
                        language,
                        "-fsyntax-only",
                        str(source),
                    ],
                    text=True,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    check=False,
                )
                self.assertEqual(completed.returncode, 0, f"{language}:\n{completed.stderr}")

    def test_application_owned_qd_storage_is_generated(self) -> None:
        generated = generate_sdk(document())
        stubs = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        self.assertIn('.section .bss.mac68k.quickdraw,"aw",@nobits', stubs)
        self.assertIn(".p2align 1", stubs)
        self.assertIn(".globl  qd", stubs)
        self.assertIn(".hidden qd", stubs)
        self.assertIn("qd:\n        .space  206", stubs)
        self.assertEqual(
            generated.manifest["runtime_objects"],
            {
                "configured": 1,
                "defined": ["qd"],
                "absent": [],
                "rejected": [],
            },
        )
        reference = generated.files[pathlib.Path("API_REFERENCE.md")]
        self.assertIn("Generated application-owned storage", reference)
        self.assertIn("`.bss.mac68k.quickdraw`", reference)

    def test_runtime_object_type_mismatch_is_not_guessed(self) -> None:
        value = document()
        declarations = value["declarations"]
        assert isinstance(declarations, dict)
        variables = declarations["variables"]
        assert isinstance(variables, list)
        qd = next(item for item in variables if item["name"] == "qd")
        qd["canonical_type"] = "Consumer *"
        qd["type"] = "Consumer *"

        generated = generate_sdk(value)
        stubs = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        self.assertNotIn("\nqd:\n", stubs)
        self.assertEqual(generated.manifest["runtime_objects"]["defined"], [])
        self.assertEqual(generated.manifest["runtime_objects"]["rejected"], ["qd"])
        unsupported = generated.files[pathlib.Path("UNSUPPORTED.md")]
        self.assertIn("runtime-object", unsupported)
        self.assertIn("Consumer *", unsupported)

    def test_runtime_object_layout_mismatch_is_not_guessed(self) -> None:
        value = document()
        declarations = value["declarations"]
        assert isinstance(declarations, dict)
        records = declarations["records"]
        assert isinstance(records, list)
        qd_globals = next(item for item in records if item["name"] == "QDGlobals")
        qd_globals["size"] = 204

        generated = generate_sdk(value)
        stubs = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        self.assertNotIn("\nqd:\n", stubs)
        self.assertEqual(generated.manifest["runtime_objects"]["defined"], [])
        self.assertEqual(generated.manifest["runtime_objects"]["rejected"], ["qd"])
        unsupported = generated.files[pathlib.Path("UNSUPPORTED.md")]
        self.assertIn("size/alignment 204/2", unsupported)
        self.assertIn("configured 206/2", unsupported)

    def test_unorderable_generation_fails_explicitly(self) -> None:
        value = document()
        declarations = value["declarations"]
        assert isinstance(declarations, dict)
        declarations["typedefs"] = [{"name": "A", "type": "B"}, {"name": "B", "type": "A"}]
        declarations["records"] = []
        with self.assertRaisesRegex(ImportFailure, "cannot order generated C declarations"):
            generate_sdk(value)


if __name__ == "__main__":
    unittest.main()
