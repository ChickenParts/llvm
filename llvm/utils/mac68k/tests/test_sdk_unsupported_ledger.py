#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import json
import pathlib
import sys
import unittest
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "api"))

from mac68k_importer.sdkgen import GeneratedSDK
from mac68k_importer import sdkgen_ledger


class UnsupportedLedgerTests(unittest.TestCase):
    def test_parser_sorts_rows_and_preserves_reason_pipes(self) -> None:
        text = """# SDK declarations requiring manual work

| Category | Name | Reason |
|---|---|---|
| `routine` | `Zulu` | selector A | selector B |
| `macro` | `Alpha` | invalid replacement |
"""
        self.assertEqual(
            sdkgen_ledger._parse_unsupported(text),
            [
                {
                    "category": "macro",
                    "name": "Alpha",
                    "reason": "invalid replacement",
                },
                {
                    "category": "routine",
                    "name": "Zulu",
                    "reason": "selector A | selector B",
                },
            ],
        )

    def test_document_contains_stable_counts(self) -> None:
        document = sdkgen_ledger._unsupported_document(
            [
                {"category": "routine", "name": "B", "reason": "r2"},
                {"category": "macro", "name": "A", "reason": "r1"},
                {"category": "routine", "name": "C", "reason": "r1"},
            ],
            profile={"id": "system7-m68000"},
            source_aggregate_sha256="a" * 64,
        )
        self.assertEqual(document["total"], 3)
        self.assertEqual(document["by_category"], {"macro": 1, "routine": 2})
        self.assertEqual(document["by_reason"], {"r1": 2, "r2": 1})
        self.assertEqual(
            [item["name"] for item in document["declarations"]],
            ["A", "B", "C"],
        )

    def test_generator_emits_machine_readable_ledger(self) -> None:
        base = GeneratedSDK(
            {
                pathlib.Path("UNSUPPORTED.md"): (
                    "# SDK declarations requiring manual work\n\n"
                    "| Category | Name | Reason |\n"
                    "|---|---|---|\n"
                    "| `routine` | `NeedsGlue` | unsupported ABI |\n"
                    "| `macro` | `Broken` | invalid replacement |\n"
                ),
                pathlib.Path("generation.json"): "{}\n",
            },
            {
                "format": "llvm-mac68k-sdk-generation",
                "version": 1,
                "outputs": ["UNSUPPORTED.md"],
                "unsupported": 2,
            },
        )
        document = {
            "profile": {"id": "system7-m68000"},
            "source": {"aggregate_sha256": "a" * 64},
        }
        with mock.patch.object(
            sdkgen_ledger, "generate_complete_sdk", return_value=base
        ):
            generated = sdkgen_ledger.generate_sdk(document)

        ledger = json.loads(generated.files[pathlib.Path("unsupported.json")])
        manifest = json.loads(generated.files[pathlib.Path("generation.json")])
        self.assertEqual(ledger["total"], 2)
        self.assertEqual(ledger["by_category"], {"macro": 1, "routine": 1})
        self.assertEqual(manifest["unsupported"], 2)
        self.assertEqual(
            manifest["unsupported_by_category"],
            {"macro": 1, "routine": 1},
        )
        self.assertIn("unsupported.json", manifest["outputs"])
        self.assertEqual(
            generated.files[pathlib.Path("unsupported.json")],
            sdkgen_ledger.stable_json(ledger),
        )

    def test_parser_rejects_malformed_generated_rows(self) -> None:
        with self.assertRaisesRegex(
            sdkgen_ledger.ImportFailure, "malformed declaration row"
        ):
            sdkgen_ledger._parse_unsupported(
                "| `routine` | `Broken` | missing final delimiter\n"
            )


if __name__ == "__main__":
    unittest.main()
