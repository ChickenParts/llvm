#!/usr/bin/env python3
"""Regression tests for strict IA-16 release matrix manifest parsing."""
from __future__ import annotations

import csv
import sys
import tempfile
import unittest
from pathlib import Path

UTILS_DIR = Path(__file__).resolve().parents[1]
if str(UTILS_DIR) not in sys.path:
    sys.path.insert(0, str(UTILS_DIR))

import _ia16_release_acceptance as release
import _ia16_release_acceptance_core as core

TEST_MATRIX = {
    "cpus": ["8086"],
    "models": ["tiny"],
    "optimizations": ["-O0"],
    "debug_levels": ["none"],
    "formats": ["elf"],
    "float_modes": ["default"],
}
CELL = "8086-tiny-O0-none-elf-default"


class ReleaseMatrixManifestTest(unittest.TestCase):
    def setUp(self) -> None:
        self.original_matrix = release.MATRIX
        self.original_cells = release.MATRIX_CELLS
        release.MATRIX = TEST_MATRIX
        release.MATRIX_CELLS = 1

        self.temporary = tempfile.TemporaryDirectory()
        self.directory = Path(self.temporary.name)
        for child in ("objects", "logs", "disassembly"):
            (self.directory / child).mkdir()

        self.object_path = self.directory / "objects" / f"{CELL}.o"
        self.log_path = self.directory / "logs" / f"{CELL}.log"
        self.disassembly_path = self.directory / "disassembly" / f"{CELL}.txt"
        self.object_path.write_bytes(b"test IA-16 object")
        self.log_path.write_text("compiler log\n", encoding="utf-8")
        self.disassembly_path.write_text("0000: 90 nop\n", encoding="utf-8")

        self.row = {
            "cell": CELL,
            "cpu": "8086",
            "model": "tiny",
            "optimization": "-O0",
            "debug": "none",
            "format": "elf",
            "float_mode": "default",
            "status": "passed",
            "object_format": "elf32-ia16",
            "bytes": str(self.object_path.stat().st_size),
            "sha256": core.sha256(self.object_path),
            "seconds": "0.125",
            "log": str(self.log_path),
            "log_bytes": str(self.log_path.stat().st_size),
            "log_sha256": core.sha256(self.log_path),
            "disassembly_bytes": str(self.disassembly_path.stat().st_size),
            "disassembly_sha256": core.sha256(self.disassembly_path),
            "reason": "",
        }
        self.run = release.Run.__new__(release.Run)

    def tearDown(self) -> None:
        release.MATRIX = self.original_matrix
        release.MATRIX_CELLS = self.original_cells
        self.temporary.cleanup()

    def write_manifest(
        self,
        fields: tuple[str, ...] = release.MATRIX_FIELDS,
        values: list[str] | None = None,
    ) -> None:
        if values is None:
            values = [self.row[field] for field in fields]
        with (self.directory / "manifest.tsv").open(
            "w", encoding="utf-8", newline=""
        ) as stream:
            writer = csv.writer(stream, delimiter="\t")
            writer.writerow(fields)
            writer.writerow(values)

    def verify(self) -> tuple[bool, list[str]]:
        notes: list[str] = []
        return self.run._verify_matrix_rows(self.directory, notes), notes

    def test_accepts_exact_release_schema(self) -> None:
        self.write_manifest()
        valid, notes = self.verify()
        self.assertTrue(valid, notes)
        self.assertEqual(notes, [])

    def test_rejects_duplicate_header(self) -> None:
        fields = (*release.MATRIX_FIELDS, "cell")
        self.write_manifest(fields)
        valid, notes = self.verify()
        self.assertFalse(valid)
        self.assertTrue(
            any("duplicate fields: cell" in note for note in notes), notes
        )

    def test_rejects_reordered_header(self) -> None:
        fields = list(release.MATRIX_FIELDS)
        fields[0], fields[1] = fields[1], fields[0]
        self.write_manifest(tuple(fields))
        valid, notes = self.verify()
        self.assertFalse(valid)
        self.assertIn(
            "matrix manifest fields are not in release schema order", notes
        )

    def test_rejects_short_and_long_rows(self) -> None:
        exact_values = [self.row[field] for field in release.MATRIX_FIELDS]
        for label, values in (
            ("short", exact_values[:-1]),
            ("long", [*exact_values, "forged"]),
        ):
            with self.subTest(label=label):
                self.write_manifest(values=values)
                valid, notes = self.verify()
                self.assertFalse(valid)
                self.assertTrue(
                    any("malformed rows at lines 2" in note for note in notes),
                    notes,
                )

    def test_rejects_non_finite_elapsed_time(self) -> None:
        for value in ("nan", "inf", "-inf"):
            with self.subTest(value=value):
                self.row["seconds"] = value
                self.write_manifest()
                valid, notes = self.verify()
                self.assertFalse(valid)
                self.assertIn(f"{CELL}: invalid elapsed time", notes)

    def test_rejects_falsified_log_evidence(self) -> None:
        for field, value, expected in (
            ("log_bytes", "1", "recorded log size does not match artifact"),
            ("log_sha256", "0" * 64, "recorded log hash does not match artifact"),
        ):
            with self.subTest(field=field):
                original = self.row[field]
                self.row[field] = value
                try:
                    self.write_manifest()
                    valid, notes = self.verify()
                finally:
                    self.row[field] = original
                self.assertFalse(valid)
                self.assertTrue(any(expected in note for note in notes), notes)

    def test_rejects_falsified_disassembly_evidence(self) -> None:
        for field, value, expected in (
            (
                "disassembly_bytes",
                "1",
                "recorded disassembly size does not match artifact",
            ),
            (
                "disassembly_sha256",
                "0" * 64,
                "recorded disassembly hash does not match artifact",
            ),
        ):
            with self.subTest(field=field):
                original = self.row[field]
                self.row[field] = value
                try:
                    self.write_manifest()
                    valid, notes = self.verify()
                finally:
                    self.row[field] = original
                self.assertFalse(valid)
                self.assertTrue(any(expected in note for note in notes), notes)

    def test_rejects_symlinked_evidence(self) -> None:
        replacement = self.directory / "outside.log"
        replacement.write_text("compiler log\n", encoding="utf-8")
        self.log_path.unlink()
        try:
            self.log_path.symlink_to(replacement)
        except (NotImplementedError, OSError):
            self.skipTest("symlinks are unavailable")
        self.row["log_bytes"] = str(replacement.stat().st_size)
        self.row["log_sha256"] = core.sha256(replacement)
        self.write_manifest()
        valid, notes = self.verify()
        self.assertFalse(valid)
        self.assertIn(f"{CELL}: log artifact is a symlink", notes)


if __name__ == "__main__":
    unittest.main()
