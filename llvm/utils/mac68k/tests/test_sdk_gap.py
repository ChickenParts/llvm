#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import contextlib
import io
import json
import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "api"))

from mac68k_importer.common import ImportFailure
from mac68k_importer.sdk_gap import compare_ledgers, main, render_markdown


def _ledger(
    profile: str,
    declarations: list[tuple[str, str, str]],
) -> dict[str, object]:
    normalized = [
        {"category": category, "name": name, "reason": reason}
        for category, name, reason in sorted(declarations)
    ]
    by_category: dict[str, int] = {}
    by_reason: dict[str, int] = {}
    for item in normalized:
        by_category[item["category"]] = (
            by_category.get(item["category"], 0) + 1
        )
        by_reason[item["reason"]] = by_reason.get(item["reason"], 0) + 1
    return {
        "format": "llvm-mac68k-sdk-unsupported",
        "version": 1,
        "profile": {"id": profile},
        "source_aggregate_sha256": "a" * 64,
        "total": len(normalized),
        "by_category": dict(sorted(by_category.items())),
        "by_reason": dict(sorted(by_reason.items())),
        "declarations": normalized,
    }


def _write(path: pathlib.Path, document: dict[str, object]) -> None:
    path.write_text(
        json.dumps(document, indent=2) + "\n", encoding="utf-8"
    )


class GapDiffTests(unittest.TestCase):
    def test_diff_tracks_additions_resolutions_and_reason_changes(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            baseline = temporary / "baseline.json"
            current = temporary / "current.json"
            _write(
                baseline,
                _ledger(
                    "system7-m68000",
                    [
                        ("macro", "Old", "bad replacement"),
                        ("routine", "Changed", "unknown return layout"),
                        (
                            "routine",
                            "Stable",
                            "no inline instruction sequence",
                        ),
                    ],
                ),
            )
            _write(
                current,
                _ledger(
                    "system7-m68000",
                    [
                        (
                            "routine",
                            "Changed",
                            "aggregate result unsupported",
                        ),
                        (
                            "routine",
                            "New",
                            "register ABI unsupported",
                        ),
                        (
                            "routine",
                            "Stable",
                            "no inline instruction sequence",
                        ),
                    ],
                ),
            )
            document = compare_ledgers(baseline, current)

        self.assertEqual(
            document["summary"],
            {
                "delta": 0,
                "added": 2,
                "resolved": 2,
                "unchanged": 1,
                "regressions": 2,
                "improvements": 2,
            },
        )
        self.assertEqual(
            document["changed_declarations"][0]["name"], "Changed"
        )
        markdown = render_markdown(document)
        self.assertIn("`New`", markdown)
        self.assertIn("`Old`", markdown)

    def test_directory_resolution_accepts_build_and_generated_roots(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            root = pathlib.Path(temporary_name)
            generated = root / "generated"
            generated.mkdir()
            _write(
                generated / "unsupported.json",
                _ledger("system7-m68000", []),
            )
            document = compare_ledgers(root, generated)
        self.assertEqual(document["summary"]["unchanged"], 0)

    def test_profile_mismatch_is_rejected_unless_explicit(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            root = pathlib.Path(temporary_name)
            baseline = root / "baseline.json"
            current = root / "current.json"
            _write(baseline, _ledger("system6-m68000", []))
            _write(current, _ledger("system7-m68000", []))
            with self.assertRaisesRegex(ImportFailure, "profiles differ"):
                compare_ledgers(baseline, current)
            document = compare_ledgers(
                baseline, current, allow_profile_mismatch=True
            )
        self.assertFalse(document["profile_match"])

    def test_inconsistent_counts_are_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            path = pathlib.Path(temporary_name) / "bad.json"
            document = _ledger(
                "system7-m68000",
                [("routine", "A", "unsupported")],
            )
            document["by_category"] = {"routine": 2}
            _write(path, document)
            with self.assertRaisesRegex(ImportFailure, "by_category"):
                compare_ledgers(path, path)

    def test_fail_on_regression_and_json_output(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            root = pathlib.Path(temporary_name)
            baseline = root / "baseline.json"
            current = root / "current.json"
            output = root / "diff.json"
            _write(baseline, _ledger("system7-m68000", []))
            _write(
                current,
                _ledger(
                    "system7-m68000",
                    [("routine", "New", "unsupported")],
                ),
            )
            with contextlib.redirect_stdout(io.StringIO()):
                result = main(
                    [
                        str(baseline),
                        str(current),
                        "--format",
                        "json",
                        "--fail-on-regression",
                        "-o",
                        str(output),
                    ]
                )
            parsed = json.loads(output.read_text(encoding="utf-8"))
        self.assertEqual(result, 1)
        self.assertEqual(parsed["summary"]["regressions"], 1)


if __name__ == "__main__":
    unittest.main()
