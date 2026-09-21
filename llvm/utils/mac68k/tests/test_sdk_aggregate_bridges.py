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


def _import_document(
    *,
    records: list[dict[str, object]],
    routines: list[dict[str, object]],
    typedefs: list[dict[str, object]],
) -> dict[str, object]:
    digest = "a" * 64
    return {
        "format": "llvm-mac68k-api-import",
        "schema_version": 1,
        "profile": {
            "id": "system7-m68000",
            "target": "m68k-apple-classic",
            "description": "aggregate bridge fixture",
            "predefines": {},
        },
        "source": {
            "sdk_root_hint": "SDK",
            "requested_header": "AggregateFixture.h",
            "requested_header_sha256": digest,
            "files": [{"path": "AggregateFixture.h", "sha256": digest}],
        },
        "tool": {"name": "test"},
        "declarations": {
            "typedefs": typedefs,
            "records": records,
            "enums": [],
            "routines": routines,
        },
        "diagnostics": [],
    }


def _routine(
    name: str,
    return_type: str,
    parameters: list[tuple[str, str]],
    *,
    kind: str = "stack-trap",
) -> dict[str, object]:
    values = [
        {"name": parameter_name, "type": parameter_type}
        for parameter_name, parameter_type in parameters
    ]
    if kind.startswith("register"):
        for value in values:
            value["register"] = "d0"
    return {
        "name": name,
        "return_type": return_type,
        "parameters": values,
        "calling_convention": "pascal",
        "abi": {
            "kind": kind,
            "inline_words": ["0xA8AD"],
            "trap_words": ["0xA8AD"],
            **(
                {"return_register": "d0"}
                if return_type != "void" and kind.startswith("register")
                else {}
            ),
        },
        "source": {"file": "AggregateFixture.h"},
    }


def _assembly_body(text: str, name: str) -> str:
    start = text.index(f"{name}:")
    end = text.index(f".size   {name},.-{name}", start)
    return text[start:end]


class AggregateBridgeTests(unittest.TestCase):
    def assertInOrder(self, text: str, values: list[str]) -> None:
        position = -1
        for value in values:
            position = text.index(value, position + 1)

    def _generate(self, routines: list[dict[str, object]], *, odd: bool = False):
        typedefs = [
            {
                "name": "SInt16",
                "type": "signed short",
                "canonical_type": "short",
                "source": {"file": "AggregateFixture.h"},
            },
            {
                "name": "Boolean",
                "type": "unsigned char",
                "canonical_type": "unsigned char",
                "source": {"file": "AggregateFixture.h"},
            },
        ]
        records: list[dict[str, object]] = [
            {
                "name": "Point",
                "tag": "struct",
                "size": 4,
                "alignment": 2,
                "fields": [
                    {"name": "v", "type": "SInt16", "offset": 0},
                    {"name": "h", "type": "SInt16", "offset": 2},
                ],
                "source": {"file": "AggregateFixture.h"},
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
                "source": {"file": "AggregateFixture.h"},
            },
        ]
        if odd:
            records.append(
                {
                    "name": "OddRecord",
                    "tag": "struct",
                    "size": 3,
                    "alignment": 1,
                    "fields": [
                        {
                            "name": "bytes",
                            "type": "unsigned char[3]",
                            "offset": 0,
                        }
                    ],
                    "source": {"file": "AggregateFixture.h"},
                }
            )
        source = _import_document(
            records=records,
            routines=routines,
            typedefs=typedefs,
        )
        document = merge_header_documents({"AggregateFixture.h": source}, [])
        return generate_sdk(document)

    def test_point_and_rect_are_copied_in_pascal_stack_order(self) -> None:
        generated = self._generate(
            [
                _routine(
                    "MixedAggregate",
                    "void",
                    [
                        ("tag", "SInt16"),
                        ("point", "struct Point"),
                        ("rect", "struct Rect"),
                        ("flag", "Boolean"),
                    ],
                )
            ]
        )
        text = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        body = _assembly_body(text, "MixedAggregate")
        expected = [
            "move.w  10(%a6),-(%sp)",
            "move.l  12(%a6),-(%sp)",
            "move.l  20(%a6),-(%sp)",
            "move.l  16(%a6),-(%sp)",
            "move.b  27(%a6),%d0",
            "move.w  %d0,-(%sp)",
        ]
        self.assertInOrder(body, expected)
        self.assertEqual(generated.manifest["bridges"]["generated"], 1)

    def test_aggregate_and_pointer_mix_preserves_boolean_result_slot(self) -> None:
        generated = self._generate(
            [
                _routine(
                    "PointInRect",
                    "Boolean",
                    [
                        ("point", "struct Point"),
                        ("rect", "const struct Rect *"),
                    ],
                )
            ]
        )
        text = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        body = _assembly_body(text, "PointInRect")
        for value in (
            "suba.l  #2,%sp",
            "move.l  8(%a6),-(%sp)",
            "move.l  12(%a6),-(%sp)",
            "move.b  (%sp),%d0",
            "addq.l  #2,%sp",
        ):
            self.assertIn(value, body)

    def test_inline_and_indirect_aggregate_results_use_native_items(self) -> None:
        generated = self._generate(
            [
                _routine("ReturnPoint", "struct Point", []),
                _routine(
                    "ReturnRect",
                    "struct Rect",
                    [("tag", "SInt16")],
                ),
            ]
        )
        text = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        point = _assembly_body(text, "ReturnPoint")
        point_expected = [
            "suba.l  #4,%sp",
            ".short   0xA8AD",
            "move.l  8(%a6),%a0",
            "move.l  (%sp)+,%d1",
            "move.l  %d1,(%a0)",
            "move.l  %a0,%d0",
            "unlk    %a6",
            "move.l  (%sp),%a1",
            "addq.l  #4,%sp",
            "move.l  %a1,(%sp)",
        ]
        self.assertInOrder(point, point_expected)

        rect = _assembly_body(text, "ReturnRect")
        rect_expected = [
            "suba.l  #4,%sp",
            "move.l  8(%a6),(%sp)",
            "move.w  14(%a6),-(%sp)",
            ".short   0xA8AD",
            "move.l  8(%a6),%a0",
            "addq.l  #4,%sp",
            "move.l  %a0,%d0",
            "unlk    %a6",
            "move.l  (%sp),%a1",
            "addq.l  #4,%sp",
            "move.l  %a1,(%sp)",
        ]
        self.assertInOrder(rect, rect_expected)
        self.assertNotIn("move.l  (%sp)+,%d1", rect)

        header = generated.files[pathlib.Path("include/MacToolbox.h")]
        self.assertIn("extern struct Point ReturnPoint(void);", header)
        self.assertIn("extern struct Rect ReturnRect(SInt16 tag);", header)
        self.assertEqual(generated.manifest["bridges"]["generated"], 2)
        self.assertEqual(generated.manifest["bridges"].get("unsupported", 0), 0)

    def test_odd_sized_inline_aggregate_result_copies_exact_bytes(self) -> None:
        generated = self._generate(
            [_routine("ReturnOdd", "struct OddRecord", [])], odd=True
        )
        text = generated.files[pathlib.Path("runtime/toolbox_stubs.s")]
        body = _assembly_body(text, "ReturnOdd")
        expected = [
            "suba.l  #4,%sp",
            ".short   0xA8AD",
            "move.w  (%sp),%d1",
            "move.w  %d1,(%a0)",
            "move.b  2(%sp),%d1",
            "move.b  %d1,2(%a0)",
            "addq.l  #4,%sp",
        ]
        self.assertInOrder(body, expected)
        unsupported = generated.files[pathlib.Path("UNSUPPORTED.md")]
        self.assertNotIn("ReturnOdd", unsupported)

    def test_odd_sized_aggregate_parameter_remains_unsupported(self) -> None:
        generated = self._generate(
            [_routine("OddCall", "void", [("value", "struct OddRecord")])],
            odd=True,
        )
        unsupported = generated.files[pathlib.Path("UNSUPPORTED.md")]
        self.assertIn("OddCall", unsupported)
        self.assertIn("odd-sized by-value aggregate", unsupported)
        self.assertEqual(generated.manifest["bridges"]["unsupported"], 1)

    def test_multiregister_aggregate_parameter_and_result_stay_rejected(
        self,
    ) -> None:
        generated = self._generate(
            [
                _routine(
                    "RegisterRect",
                    "void",
                    [("rect", "struct Rect")],
                    kind="register-trap",
                ),
                _routine(
                    "RegisterReturnRect",
                    "struct Rect",
                    [],
                    kind="register-trap",
                ),
            ]
        )
        unsupported = generated.files[pathlib.Path("UNSUPPORTED.md")]
        self.assertIn("RegisterRect", unsupported)
        self.assertIn("RegisterReturnRect", unsupported)
        self.assertEqual(
            unsupported.count("requires more than one 68K register"), 2
        )
        self.assertEqual(generated.manifest["bridges"]["unsupported"], 2)


if __name__ == "__main__":
    unittest.main()
