#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import pathlib
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "api"))

from mac68k_importer.sdk import merge_header_documents
from mac68k_importer.sdkgen_complete import generate_sdk


def _routine(
    name: str,
    return_type: str,
    parameters: list[tuple[str, str]],
    *,
    kind: str = "stack-trap",
) -> dict[str, object]:
    abi: dict[str, object] = {
        "kind": kind,
        "inline_words": ["0xA8AD"],
        "trap_words": ["0xA8AD"],
    }
    if kind.startswith("register") and return_type != "void":
        abi["return_register"] = "d0"
    return {
        "name": name,
        "return_type": return_type,
        "parameters": [
            {"name": parameter_name, "type": parameter_type}
            for parameter_name, parameter_type in parameters
        ],
        "calling_convention": "pascal",
        "abi": abi,
        "source": {"file": "FloatingResultFixture.h"},
    }


def _document(routines: list[dict[str, object]]) -> dict[str, object]:
    digest = "c" * 64
    source = {
        "format": "llvm-mac68k-api-import",
        "schema_version": 1,
        "profile": {
            "id": "system7-m68000",
            "target": "m68k-apple-classic",
            "description": "floating result bridge fixture",
            "predefines": {},
        },
        "source": {
            "sdk_root_hint": "SDK",
            "requested_header": "FloatingResultFixture.h",
            "requested_header_sha256": digest,
            "files": [
                {"path": "FloatingResultFixture.h", "sha256": digest}
            ],
        },
        "tool": {"name": "test"},
        "declarations": {
            "typedefs": [
                {
                    "name": "SInt16",
                    "type": "signed short",
                    "canonical_type": "short",
                    "source": {"file": "FloatingResultFixture.h"},
                },
                {
                    "name": "Real",
                    "type": "float",
                    "canonical_type": "float",
                    "source": {"file": "FloatingResultFixture.h"},
                },
                {
                    "name": "Double",
                    "type": "double",
                    "canonical_type": "double",
                    "source": {"file": "FloatingResultFixture.h"},
                },
            ],
            "records": [],
            "enums": [],
            "routines": routines,
        },
        "diagnostics": [],
    }
    return merge_header_documents(
        {"FloatingResultFixture.h": source}, []
    )


def _assembly_body(text: str, name: str) -> str:
    start = text.index(f"{name}:")
    end = text.index(f".size   {name},.-{name}", start)
    return text[start:end]


class FloatingResultBridgeTests(unittest.TestCase):
    def assertInOrder(self, text: str, values: list[str]) -> None:
        position = -1
        for value in values:
            position = text.index(value, position + 1)

    def test_real_and_double_use_native_pascal_result_items(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "ReturnReal",
                        "Real",
                        [("tag", "SInt16")],
                    ),
                    _routine(
                        "ReturnDouble",
                        "Double",
                        [("tag", "SInt16")],
                        kind="inline-sequence",
                    ),
                ]
            )
        )
        text = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]

        real = _assembly_body(text, "ReturnReal")
        self.assertInOrder(
            real,
            [
                "suba.l  #4,%sp",
                "move.w  10(%a6),-(%sp)",
                ".short   0xA8AD",
                "move.l  (%sp)+,%d0",
            ],
        )

        double = _assembly_body(text, "ReturnDouble")
        self.assertInOrder(
            double,
            [
                "suba.l  #8,%sp",
                "suba.l  #4,%sp",
                "move.l  %sp,%a0",
                "addq.l  #4,%a0",
                "move.l  %a0,(%sp)",
                "move.w  10(%a6),-(%sp)",
                ".short   0xA8AD",
                "move.l  4(%sp),%d0",
                "move.l  8(%sp),%d1",
                "adda.l  #12,%sp",
            ],
        )

        header = generated.files[pathlib.Path("include/MacToolbox.h")]
        self.assertIn("Real ReturnReal(", header)
        self.assertIn("Double ReturnDouble(", header)
        self.assertEqual(generated.manifest["bridges"]["generated"], 2)
        self.assertEqual(generated.manifest["bridges"].get("unsupported", 0), 0)

    def test_register_real_result_uses_native_result_register(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "RegisterRealResult",
                        "Real",
                        [],
                        kind="register-trap",
                    )
                ]
            )
        )
        unsupported = generated.files[pathlib.Path("UNSUPPORTED.md")]
        self.assertNotIn("RegisterRealResult", unsupported)
        body = _assembly_body(
            generated.files[pathlib.Path("runtime/toolbox_stubs.s")],
            "RegisterRealResult",
        )
        self.assertIn(".short   0xA8AD", body)
        self.assertNotIn("__mac68k_", body)
        self.assertNotIn("move.l  %d0,%d0", body)
        self.assertEqual(generated.manifest["bridges"]["generated"], 1)
        self.assertEqual(generated.manifest["bridges"].get("unsupported", 0), 0)


if __name__ == "__main__":
    unittest.main()
