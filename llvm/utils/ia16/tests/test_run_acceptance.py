#!/usr/bin/env python3
"""Unit tests for the IA-16 acceptance harness."""
from __future__ import annotations

import contextlib
import hashlib
import importlib.util
import io
import sys
import tempfile
import unittest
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


if __name__ == "__main__":
    unittest.main()
