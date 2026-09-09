#!/usr/bin/env python3
"""Contract tests for CMake target and installed-tool naming."""
from __future__ import annotations

import importlib.util
import sys
import unittest
from pathlib import Path

HARNESS_PATH = Path(__file__).resolve().parents[1] / "run-acceptance.py"
SPEC = importlib.util.spec_from_file_location(
    "ia16_run_acceptance_build_targets", HARNESS_PATH
)
assert SPEC is not None and SPEC.loader is not None
HARNESS = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = HARNESS
SPEC.loader.exec_module(HARNESS)


class AcceptanceBuildTargetTests(unittest.TestCase):
    def test_lld_cmake_target_and_binary_name_are_not_conflated(self) -> None:
        self.assertIn("lld", HARNESS.BUILD_TARGETS)
        self.assertNotIn("ld.lld", HARNESS.BUILD_TARGETS)
        self.assertIn("ld.lld", HARNESS.REQUIRED_TOOLS)


if __name__ == "__main__":
    unittest.main()
