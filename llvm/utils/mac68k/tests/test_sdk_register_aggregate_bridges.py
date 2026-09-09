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
    parameters: list[tuple[str, str, str]],
    *,
    return_register: str | None = None,
) -> dict[str, object]:
    abi: dict[str, object] = {
        "kind": "register-trap",
        "inline_words": ["0xA8AD"],
        "trap_words": ["0xA8AD"],
    }
    if return_register is not None:
        abi["return_register"] = return_register
    return {
        "name": name,
        "return_type": return_type,
        "parameters": [
            {"name": value_name, "type": value_type, "register": register}
            for value_name, value_type, register in parameters
        ],
        "calling_convention": "pascal",
        "abi": abi,
        "source": {"file": "RegisterAggregateFixture.h"},
    }


def _document(routines: list[dict[str, object]]) -> dict[str, object]:
    digest = "b" * 64
    source = {
        "format": "llvm-mac68k-api-import",
        "schema_version": 1,
        "profile": {
            "id": "system7-m68000",
            "target": "m68k-apple-classic",
            "description": "register aggregate bridge fixture",
            "predefines": {},
        },
        "source": {
            "sdk_root_hint": "SDK",
            "requested_header": "RegisterAggregateFixture.h",
            "requested_header_sha256": digest,
            "files": [
                {"path": "RegisterAggregateFixture.h", "sha256": digest}
            ],
        },
        "tool": {"name": "test"},
        "declarations": {
            "typedefs": [
                {
                    "name": "SInt16",
                    "type": "signed short",
                    "canonical_type": "short",
                    "source": {"file": "RegisterAggregateFixture.h"},
                }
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
                    "source": {"file": "RegisterAggregateFixture.h"},
                },
                {
                    "name": "Rect",
                    "tag": "struct",
                    "size": 8,
                    "alignment": 2,
                    "fields": [
                        {"name": "top", "type": "SInt16", "offset": 0},
                        {"name": "left", "type": "SInt16", "offset": 2},
                        {"name": "bottom", "type": "SInt16", "offset": 4},
                        {"name": "right", "type": "SInt16", "offset": 6},
                    ],
                    "source": {"file": "RegisterAggregateFixture.h"},
                },
                {
                    "name": "TinyPair",
                    "tag": "struct",
                    "size": 2,
                    "alignment": 1,
                    "fields": [
                        {"name": "first", "type": "unsigned char", "offset": 0},
                        {"name": "second", "type": "unsigned char", "offset": 1},
                    ],
                    "source": {"file": "RegisterAggregateFixture.h"},
                },
                {
                    "name": "PackedLong",
                    "tag": "struct",
                    "size": 4,
                    "alignment": 1,
                    "fields": [
                        {
                            "name": "bytes",
                            "type": "unsigned char[4]",
                            "offset": 0,
                        }
                    ],
                    "source": {"file": "RegisterAggregateFixture.h"},
                },
            ],
            "enums": [],
            "routines": routines,
        },
        "diagnostics": [],
    }
    return merge_header_documents(
        {"RegisterAggregateFixture.h": source}, []
    )


def _assembly_body(text: str, name: str) -> str:
    start = text.index(f"{name}:")
    end = text.index(f".size   {name},.-{name}", start)
    return text[start:end]


class RegisterAggregateBridgeTests(unittest.TestCase):
    def assertInOrder(self, text: str, values: list[str]) -> None:
        position = -1
        for value in values:
            position = text.index(value, position + 1)

    def test_four_byte_parameter_uses_declared_register(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "RegisterPointParameter",
                        "void",
                        [("point", "struct Point", "d2")],
                    )
                ]
            )
        )
        text = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        body = _assembly_body(text, "RegisterPointParameter")
        self.assertInOrder(
            body,
            ["move.l  8(%a6),%d2", ".short   0xA8AD"],
        )
        self.assertEqual(generated.manifest["bridges"]["generated"], 1)

    def test_every_usable_register_accepts_four_byte_parameter(self) -> None:
        registers = [
            *(f"d{index}" for index in range(8)),
            *(f"a{index}" for index in range(6)),
        ]
        for register in registers:
            with self.subTest(register=register):
                generated = generate_sdk(
                    _document(
                        [
                            _routine(
                                "RegisterPointParameter",
                                "void",
                                [("point", "struct Point", register)],
                            )
                        ]
                    )
                )
                text = generated.files[
                    pathlib.Path("runtime/toolbox_stubs.s")
                ]
                body = _assembly_body(text, "RegisterPointParameter")
                self.assertIn(f"move.l  8(%a6),%{register}", body)

    def test_four_byte_result_is_copied_to_c_sret_storage(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "RegisterPointResult",
                        "struct Point",
                        [("tag", "SInt16", "d0")],
                        return_register="d1",
                    )
                ]
            )
        )
        text = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        body = _assembly_body(text, "RegisterPointResult")
        self.assertInOrder(
            body,
            [
                "move.w  14(%a6),%d0",
                ".short   0xA8AD",
                "move.l  8(%a6),%a0",
                "move.l  %d1,(%a0)",
                "move.l  %a0,%d0",
                "unlk    %a6",
                "move.l  (%sp),%a1",
                "addq.l  #4,%sp",
                "move.l  %a1,(%sp)",
            ],
        )
        header = generated.files[pathlib.Path("include/MacToolbox.h")]
        self.assertIn(
            "extern struct Point RegisterPointResult(SInt16 tag);", header
        )

    def test_a0_result_preserves_bits_while_loading_sret_pointer(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "RegisterPointResultA0",
                        "struct Point",
                        [],
                        return_register="a0",
                    )
                ]
            )
        )
        text = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        body = _assembly_body(text, "RegisterPointResultA0")
        self.assertInOrder(
            body,
            [
                ".short   0xA8AD",
                "move.l  8(%a6),%a1",
                "move.l  %a0,(%a1)",
                "move.l  %a1,%d0",
            ],
        )

    def test_every_usable_register_accepts_four_byte_result(self) -> None:
        registers = [
            *(f"d{index}" for index in range(8)),
            *(f"a{index}" for index in range(6)),
        ]
        for register in registers:
            with self.subTest(register=register):
                generated = generate_sdk(
                    _document(
                        [
                            _routine(
                                "RegisterPointResult",
                                "struct Point",
                                [],
                                return_register=register,
                            )
                        ]
                    )
                )
                text = generated.files[
                    pathlib.Path("runtime/toolbox_stubs.s")
                ]
                body = _assembly_body(text, "RegisterPointResult")
                pointer = "a1" if register == "a0" else "a0"
                self.assertIn(f"move.l  8(%a6),%{pointer}", body)
                self.assertIn(
                    f"move.l  %{register},(%{pointer})", body
                )
                self.assertIn(f"move.l  %{pointer},%d0", body)

    def test_frame_and_stack_pointer_registers_stay_rejected(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "RegisterPointParameterA6",
                        "void",
                        [("point", "struct Point", "a6")],
                    ),
                    _routine(
                        "RegisterPointParameterA7",
                        "void",
                        [("point", "struct Point", "a7")],
                    ),
                    _routine(
                        "RegisterPointResultA6",
                        "struct Point",
                        [],
                        return_register="a6",
                    ),
                    _routine(
                        "RegisterPointResultA7",
                        "struct Point",
                        [],
                        return_register="a7",
                    ),
                ]
            )
        )
        unsupported = generated.files[pathlib.Path("UNSUPPORTED.md")]
        self.assertIn("RegisterPointParameterA6", unsupported)
        self.assertIn("frame-pointer register parameter", unsupported)
        self.assertIn("RegisterPointParameterA7", unsupported)
        self.assertIn("stack-pointer register parameter", unsupported)
        self.assertIn("RegisterPointResultA6", unsupported)
        self.assertIn("frame-pointer return register", unsupported)
        self.assertIn("RegisterPointResultA7", unsupported)
        self.assertIn("stack-pointer return register", unsupported)
        self.assertEqual(generated.manifest["bridges"]["unsupported"], 4)

    def test_ambiguous_and_multiregister_aggregates_stay_explicit(self) -> None:
        generated = generate_sdk(
            _document(
                [
                    _routine(
                        "RegisterByteArray",
                        "void",
                        [("value", "unsigned char[4]", "d0")],
                    ),
                    _routine(
                        "RegisterTinyPair",
                        "void",
                        [("value", "struct TinyPair", "d0")],
                    ),
                    _routine(
                        "RegisterRect",
                        "void",
                        [("value", "struct Rect", "d0")],
                    ),
                    _routine(
                        "RegisterRectResult",
                        "struct Rect",
                        [],
                        return_register="d0",
                    ),
                    _routine(
                        "RegisterPackedLongResult",
                        "struct PackedLong",
                        [],
                        return_register="d1",
                    ),
                ]
            )
        )
        unsupported = generated.files[pathlib.Path("UNSUPPORTED.md")]
        self.assertIn("RegisterByteArray", unsupported)
        self.assertIn("C array-parameter decay", unsupported)
        self.assertIn("RegisterTinyPair", unsupported)
        self.assertIn("no modeled register justification rule", unsupported)
        self.assertIn("RegisterRect", unsupported)
        self.assertIn("requires more than one 68K register", unsupported)
        self.assertIn("RegisterRectResult", unsupported)
        self.assertIn("RegisterPackedLongResult", unsupported)
        self.assertIn(
            "requires at least two-byte destination alignment", unsupported
        )
        self.assertEqual(generated.manifest["bridges"]["unsupported"], 5)


if __name__ == "__main__":
    unittest.main()
