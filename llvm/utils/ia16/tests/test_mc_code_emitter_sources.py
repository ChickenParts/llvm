#!/usr/bin/env python3
"""Source-contract tests for IA-16 MC code-emitter wrappers."""
from __future__ import annotations

import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
SOURCE = REPO_ROOT / "llvm/lib/Target/X86/MCTargetDesc/X86MCCodeEmitter.cpp"


class MCCodeEmitterSourceTests(unittest.TestCase):
    def test_mcvalue_definition_is_included_before_stack_instances(self) -> None:
        text = SOURCE.read_text(encoding="utf-8")
        include = text.index('#include "llvm/MC/MCValue.h"')
        first_instance = text.index("MCValue ")
        self.assertLess(include, first_instance)


if __name__ == "__main__":
    unittest.main()
