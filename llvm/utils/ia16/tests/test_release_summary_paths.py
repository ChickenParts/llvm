#!/usr/bin/env python3
"""Tests for release-matrix summary path binding."""
from __future__ import annotations

import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
WRAPPER_PATH = REPO_ROOT / "llvm/utils/ia16/run-release-acceptance.py"


def load_wrapper():
    spec = importlib.util.spec_from_file_location(
        "ia16_release_summary_path_test", WRAPPER_PATH
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


class ReleaseSummaryPathTests(unittest.TestCase):
    def setUp(self) -> None:
        self.wrapper = load_wrapper()
        self.verifier = object.__new__(self.wrapper.Run)

    def test_accepts_exact_or_absent_summary_paths(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary).resolve()
            summary = {
                "manifest": str(directory / "manifest.tsv"),
                "failures": str(directory / "failures.json"),
                "provenance": str(directory / "provenance.json"),
            }
            notes: list[str] = []
            self.assertTrue(
                self.verifier._verify_summary_paths(summary, directory, notes), notes
            )
            self.assertEqual(notes, [])

            notes = []
            self.assertTrue(
                self.verifier._verify_summary_paths({}, directory, notes), notes
            )
            self.assertIn("canonical report paths used", notes[0])

    def test_rejects_redirected_summary_paths(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary).resolve()
            valid = {
                "manifest": str(directory / "manifest.tsv"),
                "failures": str(directory / "failures.json"),
                "provenance": str(directory / "provenance.json"),
            }
            for field in valid:
                with self.subTest(field=field):
                    summary = dict(valid)
                    summary[field] = str(directory / "forged" / field)
                    notes: list[str] = []
                    self.assertFalse(
                        self.verifier._verify_summary_paths(
                            summary, directory, notes
                        ),
                        notes,
                    )
                    self.assertTrue(
                        any(
                            f"summary {field} path does not match" in note
                            for note in notes
                        ),
                        notes,
                    )


if __name__ == "__main__":
    unittest.main()
