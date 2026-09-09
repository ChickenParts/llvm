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
    parameter_registers: list[str] | None = None,
    return_register: str = "d0",
) -> dict[str, object]:
    values: list[dict[str, object]] = [
        {"name": parameter_name, "type": parameter_type}
        for parameter_name, parameter_type in parameters
    ]
    if kind.startswith("register"):
        registers = parameter_registers or ["d0"] * len(values)
        if len(registers) != len(values):
            raise ValueError("register count does not match parameter count")
        for value, register in zip(values, registers):
            value["register"] = register
    abi: dict[str, object] = {
        "kind": kind,
        "inline_words": ["0xA8AD"],
        "trap_words": ["0xA8AD"],
    }
    if kind.startswith("register") and return_type != "void":
        abi["return_register"] = return_register
    return {
        "name": name,
        "return_type": return_type,
        "parameters": values,
        "calling_convention": "pascal",
        "abi": abi,
        "source": {"file": "FloatingParameterFixture.h"},
    }


def _document(routines: list[dict[str, object]]) -> dict[str, object]:
    digest = "d" * 64
    source = {
        "format": "llvm-mac68k-api-import",
        "schema_version": 1,
        "profile": {
            "id": "system7-m68000",
            "target": "m68k-apple-classic",
            "description": "floating parameter bridge fixture",
            "predefines": {},
        },
        "source": {
            "sdk_root_hint": "SDK",
            "requested_header": "FloatingParameterFixture.h",
            "requested_header_sha256": digest,
            "files": [
                {"path": "FloatingParameterFixture.h", "sha256": digest}
            ],
        },
        "tool": {"name": "test"},
        "declarations": {
            "typedefs": [
                {
                    "name": "SInt16",
                    "type": "signed short",
                    "canonical_type": "short",
                    "source": {"file": "FloatingParameterFixture.h"},
                },
                {
                    "name": "Real",
                    "type": "float",
                    "canonical_type": "float",
                    "source": {"file": "FloatingParameterFixture.h"},
                },
                {
                    "name": "Double",
                    "type": "double",
                    "canonical_type": "double",
                    "source": {"file": "FloatingParameterFixture.h"},
                },
            ],
            "records": [
                {
                    "name": "Point",
                    "tag": "struct",
                    "size": 4,
                    "alignment": 2,
                    "fields": [
                        {"name": "v", "type": "SInt16", "offset": 0},
                        {"name": "h", "type": "SInt16", "offset": 2},
                    ],
                    "source": {"file": "FloatingParameterFixture.h"},
                }
            ],
            "enums": [],
            "routines": routines,
        },
        "diagnostics": [],
    }
    return merge_header_documents(
        {"FloatingParameterFixture.h": source}, []
    )


def _assembly_body(text: str, name: str) -> str:
    start = text.index(f"{name}:")
    end = text.index(f".size   {name},.-{name}", start)
    return text[start:end]


class FloatingParameterBridgeTests(unittest.TestCase):
    def assertInOrder(self, text: str, values: list[str]) -> None:
        position = -1
        for value in values:
            position = text.index(value, position + 1)

    def test_mixed_real_and_double_use_distinct_extended_temporaries(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "TakeFloating",
                        "void",
                        [
                            ("head", "SInt16"),
                            ("realValue", "Real"),
                            ("middle", "SInt16"),
                            ("doubleValue", "Double"),
                            ("tail", "SInt16"),
                        ],
                    )
                ]
            )
        )
        text = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        body = _assembly_body(text, "TakeFloating")
        self.assertInOrder(
            body,
            [
                "link.w  %a6,#-20",
                "movem.l %d2-%d7/%a2-%a5,-(%sp)",
                "move.l  12(%a6),-(%sp)",
                "pea     -10(%a6)",
                "jsr     __mac68k_float_bits_to_extended",
                "addq.l  #8,%sp",
                "move.l  24(%a6),-(%sp)",
                "move.l  20(%a6),-(%sp)",
                "pea     -20(%a6)",
                "jsr     __mac68k_double_bits_to_extended",
                "adda.l  #12,%sp",
                "move.w  10(%a6),-(%sp)",
                "pea     -10(%a6)",
                "move.w  18(%a6),-(%sp)",
                "pea     -20(%a6)",
                "move.w  30(%a6),-(%sp)",
                ".short   0xA8AD",
            ],
        )
        self.assertEqual(body.count("pea     -10(%a6)"), 2)
        self.assertEqual(body.count("pea     -20(%a6)"), 2)
        self.assertEqual(generated.manifest["bridges"]["generated"], 1)
        self.assertEqual(generated.manifest["bridges"].get("unsupported", 0), 0)

    def test_floating_parameters_compose_with_result_items(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "ReturnDoubleFromReal",
                        "Double",
                        [("value", "Real")],
                    ),
                    _routine(
                        "ReturnPointFromReal",
                        "struct Point",
                        [("value", "Real"), ("tag", "SInt16")],
                    ),
                ]
            )
        )
        text = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]

        double = _assembly_body(text, "ReturnDoubleFromReal")
        self.assertInOrder(
            double,
            [
                "link.w  %a6,#-10",
                "move.l  8(%a6),-(%sp)",
                "pea     -10(%a6)",
                "jsr     __mac68k_float_bits_to_extended",
                "suba.l  #8,%sp",
                "suba.l  #4,%sp",
                "pea     -10(%a6)",
                ".short   0xA8AD",
                "move.l  4(%sp),%d0",
                "move.l  8(%sp),%d1",
            ],
        )

        point = _assembly_body(text, "ReturnPointFromReal")
        self.assertInOrder(
            point,
            [
                "link.w  %a6,#-10",
                "move.l  12(%a6),-(%sp)",
                "pea     -10(%a6)",
                "jsr     __mac68k_float_bits_to_extended",
                "suba.l  #4,%sp",
                "pea     -10(%a6)",
                "move.w  18(%a6),-(%sp)",
                ".short   0xA8AD",
                "move.l  8(%a6),%a0",
            ],
        )

        header = generated.files[pathlib.Path("include/MacToolbox.h")]
        self.assertIn("Double ReturnDoubleFromReal(Real value);", header)
        self.assertIn(
            "struct Point ReturnPointFromReal(Real value, SInt16 tag);",
            header,
        )
        self.assertEqual(generated.manifest["bridges"]["generated"], 2)
        self.assertEqual(generated.manifest["bridges"].get("unsupported", 0), 0)

    def test_register_real_parameter_copies_raw_bits(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "RegisterRealParameter",
                        "void",
                        [("value", "Real")],
                        kind="register-trap",
                        parameter_registers=["d3"],
                    )
                ]
            )
        )
        body = _assembly_body(
            generated.files[pathlib.Path("runtime/toolbox_stubs.s")],
            "RegisterRealParameter",
        )
        self.assertInOrder(
            body,
            [
                "move.l  8(%a6),%d3",
                ".short   0xA8AD",
            ],
        )
        self.assertNotIn("__mac68k_", body)
        self.assertEqual(generated.manifest["bridges"]["generated"], 1)
        self.assertEqual(generated.manifest["bridges"].get("unsupported", 0), 0)

    def test_register_real_result_moves_raw_bits_to_d0(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "RegisterRealResult",
                        "Real",
                        [],
                        kind="register-inline",
                        return_register="d2",
                    )
                ]
            )
        )
        body = _assembly_body(
            generated.files[pathlib.Path("runtime/toolbox_stubs.s")],
            "RegisterRealResult",
        )
        self.assertInOrder(
            body,
            [
                ".short   0xA8AD",
                "move.l  %d2,%d0",
            ],
        )
        header = generated.files[pathlib.Path("include/MacToolbox.h")]
        self.assertIn("Real RegisterRealResult(void);", header)
        self.assertEqual(generated.manifest["bridges"]["generated"], 1)
        self.assertEqual(generated.manifest["bridges"].get("unsupported", 0), 0)

    def test_register_real_composes_with_aggregate_result(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "RegisterPointFromReal",
                        "struct Point",
                        [("value", "Real")],
                        kind="register-trap",
                        parameter_registers=["d1"],
                        return_register="d0",
                    )
                ]
            )
        )
        body = _assembly_body(
            generated.files[pathlib.Path("runtime/toolbox_stubs.s")],
            "RegisterPointFromReal",
        )
        self.assertInOrder(
            body,
            [
                "move.l  12(%a6),%d1",
                ".short   0xA8AD",
                "move.l  8(%a6),%a0",
                "move.l  %d0,(%a0)",
            ],
        )
        self.assertNotIn("__mac68k_", body)
        self.assertEqual(generated.manifest["bridges"]["generated"], 1)
        self.assertEqual(generated.manifest["bridges"].get("unsupported", 0), 0)

    def test_register_double_stays_explicitly_unsupported(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "RegisterDoubleParameter",
                        "void",
                        [("value", "Double")],
                        kind="register-trap",
                    ),
                    _routine(
                        "RegisterDoubleResult",
                        "Double",
                        [],
                        kind="register-inline",
                    ),
                ]
            )
        )
        unsupported = generated.files[pathlib.Path("UNSUPPORTED.md")]
        self.assertIn("RegisterDoubleParameter", unsupported)
        self.assertIn(
            "register-dispatched floating parameter value requires more than "
            "one 68K register",
            unsupported,
        )
        self.assertIn("RegisterDoubleResult", unsupported)
        self.assertIn(
            "register-dispatched floating return requires more than one 68K "
            "register",
            unsupported,
        )
        self.assertEqual(generated.manifest["bridges"]["unsupported"], 2)


if __name__ == "__main__":
    unittest.main()
