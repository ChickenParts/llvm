#!/usr/bin/env python3
"""Keep the IA-16 release documentation tied to the canonical protocol."""
from __future__ import annotations

import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
PROMPT = (REPO_ROOT / "llvm/docs/IA16AcceptancePrompt.md").read_text(
    encoding="utf-8"
)
TESTING = (REPO_ROOT / "llvm/docs/IA16AcceptanceTesting.md").read_text(
    encoding="utf-8"
)
STATUS = (REPO_ROOT / "llvm/docs/IA16ReleaseBlockerStatus.md").read_text(
    encoding="utf-8"
)

CURRENT_CANDIDATE = "agent/ia16-release-candidate-20260824"
SUPERSEDED_CANDIDATES = (
    "agent/ia16-release-blockers-acceptance",
    "agent/ia16-post-acceptance-candidate",
    "agent/ia16-acceptance-candidate",
    "agent/ia16-full-matrix",
)
DIRECT_HARNESS_COMMAND = "python3 llvm/utils/ia16/run-acceptance.py"
COMBINED_WRAPPER_COMMAND = (
    "python3 llvm/utils/ia16/run-release-acceptance.py"
)


class AcceptanceDocumentationTest(unittest.TestCase):
    def test_handoff_uses_the_combined_release_wrapper(self) -> None:
        self.assertIn(COMBINED_WRAPPER_COMMAND, PROMPT)
        self.assertNotIn(DIRECT_HARNESS_COMMAND, PROMPT)
        self.assertIn("CANDIDATE_BRANCH", PROMPT)
        self.assertIn("EXPECTED_SHA", PROMPT)
        self.assertIn("--require-cold-build", PROMPT)
        self.assertIn("--external", PROMPT)

    def test_generic_protocol_does_not_name_superseded_branches(self) -> None:
        for branch in SUPERSEDED_CANDIDATES:
            with self.subTest(branch=branch):
                self.assertNotIn(branch, PROMPT)
                self.assertNotIn(branch, TESTING)
        self.assertIn("run-release-acceptance.py", TESTING)
        self.assertNotIn(DIRECT_HARNESS_COMMAND, TESTING)

    def test_status_selects_one_candidate_and_marks_history_superseded(self) -> None:
        self.assertEqual(STATUS.count(CURRENT_CANDIDATE), 1)
        self.assertIn("## Superseded branches", STATUS)
        for branch in SUPERSEDED_CANDIDATES:
            with self.subTest(branch=branch):
                self.assertEqual(STATUS.count(branch), 1)
        self.assertIn("run-release-acceptance.py", STATUS)
        self.assertIn("2,880-cell", STATUS)


if __name__ == "__main__":
    unittest.main()
