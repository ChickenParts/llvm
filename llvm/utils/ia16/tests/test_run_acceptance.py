#!/usr/bin/env python3
"""Unit tests for the IA-16 acceptance harness."""
from __future__ import annotations

import argparse
import contextlib
import hashlib
import importlib.util
import io
import os
import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path

HARNESS_PATH = Path(__file__).resolve().parents[1] / "run-acceptance.py"
SPEC = importlib.util.spec_from_file_location("ia16_run_acceptance", HARNESS_PATH)
assert SPEC is not None and SPEC.loader is not None
HARNESS = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = HARNESS
SPEC.loader.exec_module(HARNESS)


class AcceptanceHarnessTests(unittest.TestCase):
    def test_parse_cmake_cache_and_validate_required_configuration(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "source"
            (source / "llvm").mkdir(parents=True)
            cache = root / "CMakeCache.txt"
            cache.write_text(
                "\n".join(
                    [
                        "// Comment",
                        "CMAKE_HOME_DIRECTORY:INTERNAL=" + str(source / "llvm"),
                        "CMAKE_GENERATOR:INTERNAL=Ninja",
                        "CMAKE_BUILD_TYPE:STRING=Release",
                        "LLVM_ENABLE_ASSERTIONS:BOOL=ON",
                        "LLVM_INCLUDE_TESTS:BOOL=TRUE",
                        "LLVM_ENABLE_PROJECTS:STRING=clang;lld",
                        "LLVM_TARGETS_TO_BUILD:STRING=X86",
                        "",
                    ]
                ),
                encoding="utf-8",
            )

            values = HARNESS.parse_cmake_cache(cache)
            self.assertEqual(values["CMAKE_GENERATOR"], "Ninja")
            self.assertEqual(
                HARNESS.cmake_cache_issues(values, source, "Release"), []
            )

            values["LLVM_ENABLE_ASSERTIONS"] = "OFF"
            issues = HARNESS.cmake_cache_issues(values, source, "Release")
            self.assertTrue(
                any("LLVM_ENABLE_ASSERTIONS" in issue for issue in issues)
            )

    def test_discovery_includes_mir_and_excludes_inputs_and_fixtures(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            good = root / "CodeGen" / "X86" / "ia16-good.mir"
            good.parent.mkdir(parents=True)
            good.write_text("# RUN: llc %s\n# ia16\n", encoding="utf-8")

            inputs = root / "CodeGen" / "X86" / "Inputs" / "ia16-fixture.ll"
            inputs.parent.mkdir(parents=True)
            inputs.write_text("; RUN: ignored\n; ia16\n", encoding="utf-8")

            no_run = root / "MC" / "ia16-data.s"
            no_run.parent.mkdir(parents=True)
            no_run.write_text("# ia16 fixture only\n", encoding="utf-8")

            unrelated = root / "MC" / "x86.s"
            unrelated.write_text("# RUN: llvm-mc %s\n# x86 only\n", encoding="utf-8")

            self.assertEqual(HARNESS.discover_ia16_tests(root), [str(good)])

    def test_discovery_ignores_scan_parent_name(self) -> None:
        # Strict acceptance reports commonly use a parent such as
        # /tmp/ia16-release-<head>.  The parent name must not make unrelated
        # RUN files look like IA-16 tests.
        with tempfile.TemporaryDirectory(prefix="ia16-release-") as directory:
            root = Path(directory)
            unrelated = root / "MC" / "x86.s"
            unrelated.parent.mkdir(parents=True)
            unrelated.write_text("# RUN: llvm-mc %s\n# x86 only\n", encoding="utf-8")

            self.assertEqual(HARNESS.discover_ia16_tests(root), [])

    def test_discovery_ignores_inputs_parent_name(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "Inputs" / "checkout"
            root.mkdir(parents=True)
            test = root / "ia16-test.ll"
            test.write_text("; RUN: llc %s\n", encoding="utf-8")
            self.assertEqual(HARNESS.discover_ia16_tests(root), [str(test)])

    def test_streaming_sha256(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "payload.bin"
            payload = (b"ia16" * 4096) + b"\x00\xff"
            path.write_bytes(payload)
            self.assertEqual(
                HARNESS.file_sha256(path),
                hashlib.sha256(payload).hexdigest(),
            )

    def test_acceptance_requires_full_pinned_provenance(self) -> None:
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr):
            with self.assertRaises(SystemExit):
                HARNESS.parse_args(["--property-cases", "0"])

            with self.assertRaises(SystemExit):
                HARNESS.parse_args(
                    [
                        "--expected-branch",
                        "candidate",
                        "--expected-head",
                        "deadbeef",
                        "--property-cases",
                        "0",
                    ]
                )

        args = HARNESS.parse_args(
            ["--allow-unpinned", "--property-cases", "0"]
        )
        self.assertTrue(args.allow_unpinned)
        self.assertIsNone(args.expected_head)

    def test_archive_and_checksum_names_are_not_duplicated(self) -> None:
        archive, checksum = HARNESS.report_archive_paths(
            Path("/tmp/ia16-results/host")
        )
        self.assertEqual(archive.name, "host.tar.gz")
        self.assertEqual(checksum.name, "host.tar.gz.sha256")

    def test_strict_external_policy_requires_86box_not_physical_hardware(self) -> None:
        self.assertEqual(
            HARNESS.REQUIRED_HOOKS["86Box"], "IA16_86BOX_TEST_CMD"
        )
        self.assertNotIn("real hardware", HARNESS.REQUIRED_HOOKS)
        self.assertEqual(
            HARNESS.OPTIONAL_HOOKS["real hardware"],
            "IA16_REAL_HW_TEST_CMD",
        )
        self.assertEqual(
            set(HARNESS.HOOKS),
            set(HARNESS.REQUIRED_HOOKS) | set(HARNESS.OPTIONAL_HOOKS),
        )

    def test_missing_optional_hardware_does_not_block_strict_external(self) -> None:
        run = HARNESS.AcceptanceRun.__new__(HARNESS.AcceptanceRun)
        run.args = argparse.Namespace(require_external=True)
        run.source = Path("/source")
        run.build = Path("/build")
        run.output = Path("/report")
        run.head = "0" * 40
        run.results = []
        run.failed = False

        with unittest.mock.patch.dict(os.environ, {}, clear=True):
            run.run_external_hooks()

        by_name = {result.name: result for result in run.results}
        self.assertTrue(by_name["86Box"].required)
        self.assertEqual(by_name["86Box"].status, "unavailable")
        self.assertFalse(by_name["real hardware"].required)
        self.assertEqual(by_name["real hardware"].status, "unavailable")
        self.assertTrue(run.failed)


if __name__ == "__main__":
    unittest.main()
