#!/usr/bin/env python3
"""Canonical dimension checks for the IA-16 release matrix."""
from __future__ import annotations

import importlib.util
import itertools
import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
MODULE_DIR = REPO_ROOT / "llvm/utils/ia16"
RUNNER_PATH = REPO_ROOT / "ia16-tests/run-matrix.py"

if str(MODULE_DIR) not in sys.path:
    sys.path.insert(0, str(MODULE_DIR))

import _ia16_release_acceptance as verifier
import _ia16_release_acceptance_core as core


def load_runner():
    spec = importlib.util.spec_from_file_location(
        "ia16_release_matrix_dimensions_runner", RUNNER_PATH
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


class ReleaseMatrixDimensionTests(unittest.TestCase):
    def test_canonical_release_dimensions_include_80486(self) -> None:
        runner = load_runner()
        cpus = ["8086", "80186", "80286", "80386", "80486"]
        self.assertEqual(core.MATRIX["cpus"], cpus)
        self.assertEqual(list(runner.DEFAULT_CPUS), cpus)
        self.assertEqual(core.MATRIX_CELLS, 1800)

        product = 1
        for values in core.MATRIX.values():
            product *= len(values)
        self.assertEqual(product, core.MATRIX_CELLS)
        self.assertEqual(len(list(itertools.product(*core.MATRIX.values()))), 1800)

    def test_strict_verifier_enumerates_every_release_cell(self) -> None:
        expected = verifier._expected_rows()
        self.assertEqual(len(expected), core.MATRIX_CELLS)
        for cpu in core.MATRIX["cpus"]:
            self.assertTrue(any(cell.startswith(f"{cpu}-") for cell in expected))


if __name__ == "__main__":
    unittest.main()
