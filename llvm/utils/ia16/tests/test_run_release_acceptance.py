#!/usr/bin/env python3
"""Unit tests for the combined IA-16 release acceptance wrapper."""
from __future__ import annotations

import hashlib
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
import textwrap
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
WRAPPER_PATH = REPO_ROOT / "llvm/utils/ia16/run-release-acceptance.py"
TEST_MATRIX = {
    "cpus": ["8086"],
    "models": ["tiny", "large"],
    "optimizations": ["-O0"],
    "debug_levels": ["none"],
    "formats": ["elf", "omf"],
    "float_modes": ["default"],
}
TEST_MATRIX_CELLS = 4


def load_wrapper():
    spec = importlib.util.spec_from_file_location(
        "ia16_run_release_acceptance", WRAPPER_PATH
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


@unittest.skipUnless(shutil.which("git"), "requires git")
class ReleaseAcceptanceTests(unittest.TestCase):
    def setUp(self) -> None:
        self.wrapper = load_wrapper()
        import _ia16_release_acceptance as implementation
        import _ia16_release_acceptance_core as core

        self.implementation = implementation
        self.core = core
        original = (
            implementation.MATRIX,
            implementation.MATRIX_CELLS,
            core.MATRIX,
            core.MATRIX_CELLS,
        )
        implementation.MATRIX = TEST_MATRIX
        implementation.MATRIX_CELLS = TEST_MATRIX_CELLS
        core.MATRIX = TEST_MATRIX
        core.MATRIX_CELLS = TEST_MATRIX_CELLS
        self.addCleanup(self._restore_matrix, original)

        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.source = self.root / "source"
        self.build = self.root / "build"
        self.source.mkdir()
        (self.source / "llvm").mkdir()
        (self.source / "llvm/CMakeLists.txt").write_text(
            "cmake_minimum_required(VERSION 3.20)\n", encoding="utf-8"
        )
        (self.source / "ia16-tests").mkdir()
        (self.source / "ia16-tests/matrix-smoke.c").write_text(
            "void matrix_entry(void) {}\n", encoding="utf-8"
        )
        self.harness = self.root / "fake-harness.py"
        self.matrix = self.root / "fake-matrix.py"
        self._write_fake_harness()
        self._write_fake_matrix()
        self._write_fake_tools()
        self._git("init")
        self._git("config", "user.name", "IA16 Test")
        self._git("config", "user.email", "ia16-test@example.invalid")
        self._git("checkout", "-b", "acceptance-test")
        self._git("add", ".")
        self._git("commit", "-m", "test fixture")
        self.head = self._git("rev-parse", "HEAD").strip()

    def _restore_matrix(self, original: tuple[object, ...]) -> None:
        (
            self.implementation.MATRIX,
            self.implementation.MATRIX_CELLS,
            self.core.MATRIX,
            self.core.MATRIX_CELLS,
        ) = original

    def _git(self, *args: str) -> str:
        result = subprocess.run(
            ["git", *args],
            cwd=self.source,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout)
        return result.stdout

    def _arguments(self, report: Path) -> list[str]:
        return [
            "--source-dir",
            str(self.source),
            "--build-dir",
            str(self.build),
            "--report-dir",
            str(report),
            "--expected-head",
            self.head,
            "--expected-branch",
            "acceptance-test",
            "--skip-configure",
            "--skip-build",
            "--harness-script",
            str(self.harness),
            "--matrix-script",
            str(self.matrix),
        ]

    def _run_mode(self, report: Path, name: str, value: str) -> int:
        old = os.environ.get(name)
        os.environ[name] = value
        try:
            return self.wrapper.main(self._arguments(report))
        finally:
            if old is None:
                os.environ.pop(name, None)
            else:
                os.environ[name] = old

    @staticmethod
    def _check(manifest: dict[str, object], name: str) -> dict[str, str]:
        return next(
            check
            for check in manifest["checks"]  # type: ignore[index]
            if check["name"] == name
        )

    def _matrix_note(self, report: Path) -> str:
        manifest = json.loads(
            (report / "release-manifest.json").read_text(encoding="utf-8")
        )
        return self._check(manifest, "full compiler matrix")["note"]

    def test_combines_pinned_harness_and_full_matrix_evidence(self) -> None:
        report = self.root / "release"
        result = self.wrapper.main(self._arguments(report))
        self.assertEqual(result, 0)

        manifest = json.loads(
            (report / "release-manifest.json").read_text(encoding="utf-8")
        )
        self.assertEqual(manifest["status"], "passed")
        self.assertEqual(manifest["expected_head"], self.head)
        self.assertEqual(manifest["matrix_cell_count"], TEST_MATRIX_CELLS)
        self.assertEqual(
            manifest["checkouts"]["initial"],
            manifest["checkouts"]["matrix"],
        )
        self.assertTrue(
            all(check["status"] == "passed" for check in manifest["checks"])
        )

        archive = report.with_suffix(".tar.gz")
        checksum = archive.with_name(f"{archive.name}.sha256")
        expected = checksum.read_text(encoding="utf-8").split()[0]
        self.assertEqual(expected, hashlib.sha256(archive.read_bytes()).hexdigest())
        with tarfile.open(archive, "r:gz") as input_archive:
            self.assertIn(
                f"{report.name}/release-manifest.json",
                input_archive.getnames(),
            )

    def test_rejects_dirty_checkout_before_children_run(self) -> None:
        marker = self.source / "llvm/CMakeLists.txt"
        marker.write_text(marker.read_text(encoding="utf-8") + "# dirty\n")
        report = self.root / "dirty-release"
        result = self.wrapper.main(self._arguments(report))
        self.assertEqual(result, 1)
        manifest = json.loads(
            (report / "release-manifest.json").read_text(encoding="utf-8")
        )
        self.assertEqual(manifest["status"], "failed")
        self.assertFalse(manifest["steps"])
        self.assertEqual(self._check(manifest, "clean checkout")["status"], "failed")

    def test_rejects_reduced_matrix_even_when_child_exits_zero(self) -> None:
        report = self.root / "reduced-release"
        result = self._run_mode(report, "FAKE_MATRIX_MODE", "reduced")
        self.assertEqual(result, 1)
        self.assertIn(f"expected integer {TEST_MATRIX_CELLS}", self._matrix_note(report))

    def test_rejects_fabricated_unique_matrix_cells(self) -> None:
        report = self.root / "fabricated-cells"
        result = self._run_mode(report, "FAKE_MATRIX_MODE", "fabricated-cell")
        self.assertEqual(result, 1)
        note = self._matrix_note(report)
        self.assertIn("omits 1 release cells", note)
        self.assertIn("contains 1 unexpected cells", note)

    def test_rejects_falsified_tool_digest(self) -> None:
        report = self.root / "bad-tool"
        result = self._run_mode(report, "FAKE_MATRIX_MODE", "bad-tool-hash")
        self.assertEqual(result, 1)
        self.assertIn(
            "clang hash does not match the built tool", self._matrix_note(report)
        )

    def test_rejects_object_digest_that_does_not_match_evidence(self) -> None:
        report = self.root / "bad-object"
        result = self._run_mode(report, "FAKE_MATRIX_MODE", "bad-object-hash")
        self.assertEqual(result, 1)
        self.assertIn(
            "recorded object hash does not match artifact",
            self._matrix_note(report),
        )

    def test_rejects_log_digest_that_does_not_match_evidence(self) -> None:
        report = self.root / "bad-log"
        result = self._run_mode(report, "FAKE_MATRIX_MODE", "bad-log-hash")
        self.assertEqual(result, 1)
        self.assertIn(
            "recorded log hash does not match artifact", self._matrix_note(report)
        )

    def test_rejects_disassembly_digest_that_does_not_match_evidence(self) -> None:
        report = self.root / "bad-disassembly"
        result = self._run_mode(
            report, "FAKE_MATRIX_MODE", "bad-disassembly-hash"
        )
        self.assertEqual(result, 1)
        self.assertIn(
            "recorded disassembly hash does not match artifact",
            self._matrix_note(report),
        )

    def test_rejects_summary_path_that_does_not_match_evidence(self) -> None:
        report = self.root / "bad-summary"
        result = self._run_mode(report, "FAKE_MATRIX_MODE", "bad-summary-path")
        self.assertEqual(result, 1)
        self.assertIn("summary manifest=", self._matrix_note(report))

    def test_rejects_harness_archive_that_differs_from_report(self) -> None:
        report = self.root / "bad-harness-archive"
        result = self._run_mode(report, "FAKE_HARNESS_MODE", "archive-mismatch")
        self.assertEqual(result, 1)
        manifest = json.loads(
            (report / "release-manifest.json").read_text(encoding="utf-8")
        )
        note = self._check(manifest, "baseline harness evidence")["note"]
        self.assertIn("does not match report directory", note)

    def _write_fake_tools(self) -> None:
        bin_dir = self.build / "bin"
        bin_dir.mkdir(parents=True)
        suffix = ".exe" if os.name == "nt" else ""
        for name in ("clang", "llvm-objdump", "llvm-nm"):
            path = bin_dir / f"{name}{suffix}"
            path.write_text(f"fake {name}\n", encoding="utf-8")
            if os.name != "nt":
                path.chmod(0o755)

    def _write_fake_harness(self) -> None:
        self.harness.write_text(
            textwrap.dedent(
                r'''#!/usr/bin/env python3
import argparse
import hashlib
import json
import os
import subprocess
import tarfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--source-dir", type=Path, required=True)
parser.add_argument("--report-dir", type=Path, required=True)
parser.add_argument("--expected-head")
parser.add_argument("--expected-branch")
args, _ = parser.parse_known_args()
args.report_dir.mkdir(parents=True)
head = subprocess.check_output(
    ["git", "rev-parse", "HEAD"], cwd=args.source_dir, text=True
).strip()
branch = subprocess.check_output(
    ["git", "branch", "--show-current"], cwd=args.source_dir, text=True
).strip()
manifest = {
    "schema": 3,
    "status": "passed",
    "scope": "in-tree",
    "git_head": head,
    "git_branch": branch,
    "expected_head": args.expected_head,
    "expected_branch": args.expected_branch,
}
(args.report_dir / "manifest.json").write_text(
    json.dumps(manifest) + "\n", encoding="utf-8"
)
provenance = args.report_dir / "provenance.json"
provenance.write_text('{"schema": 1}\n', encoding="utf-8")
archive = args.report_dir.parent / f"{args.report_dir.name}.tar.gz"
with tarfile.open(archive, "w:gz") as output:
    output.add(args.report_dir, arcname=args.report_dir.name)
digest = hashlib.sha256(archive.read_bytes()).hexdigest()
archive.with_name(f"{archive.name}.sha256").write_text(
    f"{digest}  {archive.name}\n", encoding="utf-8"
)
if os.environ.get("FAKE_HARNESS_MODE") == "archive-mismatch":
    provenance.write_text('{"schema": 2}\n', encoding="utf-8")
'''
            ),
            encoding="utf-8",
        )

    def _write_fake_matrix(self) -> None:
        self.matrix.write_text(
            textwrap.dedent(
                r'''#!/usr/bin/env python3
import argparse
import csv
import hashlib
import itertools
import json
import os
import shlex
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("bin_dir", type=Path)
parser.add_argument("--out", type=Path, required=True)
parser.add_argument("--timeout", type=int, required=True)
args = parser.parse_args()
args.out = args.out.resolve()
for child in ("objects", "logs", "disassembly"):
    (args.out / child).mkdir(parents=True)

def words(name):
    return shlex.split(os.environ[name])

def resolve_tool(name):
    suffix = ".exe" if os.name == "nt" else ""
    return (args.bin_dir.resolve() / f"{name}{suffix}").resolve()

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

dimensions = {
    "cpus": words("IA16_MATRIX_CPUS"),
    "models": words("IA16_MATRIX_MODELS"),
    "optimizations": words("IA16_MATRIX_OPT_LEVELS"),
    "debug_levels": words("IA16_MATRIX_DEBUG_LEVELS"),
    "formats": words("IA16_MATRIX_FORMATS"),
    "float_modes": words("IA16_MATRIX_FLOAT_MODES"),
}
cells = list(itertools.product(*dimensions.values()))
mode = os.environ.get("FAKE_MATRIX_MODE", "")
if mode == "reduced":
    cells = cells[:1]

tools = {}
for name in ("clang", "llvm-objdump", "llvm-nm"):
    path = resolve_tool(name)
    tools[name] = {
        "path": str(path),
        "sha256": digest(path),
        "version": f"fake {name} 1.0",
    }
if mode == "bad-tool-hash":
    tools["clang"]["sha256"] = "0" * 64

provenance = {
    "schema": 1,
    "source": os.environ["IA16_MATRIX_SOURCE"],
    "source_sha256": digest(Path(os.environ["IA16_MATRIX_SOURCE"])),
    "output": str(args.out),
    "dimensions": dimensions,
    "cell_count": len(cells),
    "timeout_seconds": args.timeout,
    "discard_objects": False,
    "tools": tools,
}
(args.out / "provenance.json").write_text(
    json.dumps(provenance) + "\n", encoding="utf-8"
)

fieldnames = (
    "cell", "cpu", "model", "optimization", "debug", "format",
    "float_mode", "status", "object_format", "bytes", "sha256",
    "seconds", "log", "log_bytes", "log_sha256", "disassembly_bytes",
    "disassembly_sha256", "reason",
)
rows = []
for index, (cpu, model, optimization, debug, object_format, float_mode) in enumerate(cells):
    opt_name = optimization[1:] if optimization.startswith("-") else optimization
    cell = "-".join((cpu, model, opt_name, debug, object_format, float_mode))
    if mode == "fabricated-cell" and index == len(cells) - 1:
        cell = "fabricated-cell"
    object_path = args.out / "objects" / f"{cell}.o"
    log_path = args.out / "logs" / f"{cell}.log"
    disassembly_path = args.out / "disassembly" / f"{cell}.txt"
    object_path.write_bytes((cell + "\n").encode())
    log_path.write_text("fake log\n", encoding="utf-8")
    disassembly_path.write_text("fake disassembly\n", encoding="utf-8")
    object_hash = digest(object_path)
    log_hash = digest(log_path)
    disassembly_hash = digest(disassembly_path)
    if index == len(cells) - 1:
        if mode == "bad-object-hash":
            object_hash = "f" * 64
        elif mode == "bad-log-hash":
            log_hash = "f" * 64
        elif mode == "bad-disassembly-hash":
            disassembly_hash = "f" * 64
    rows.append({
        "cell": cell,
        "cpu": cpu,
        "model": model,
        "optimization": optimization,
        "debug": debug,
        "format": object_format,
        "float_mode": float_mode,
        "status": "passed",
        "object_format": "elf32-ia16" if object_format == "elf" else "omf-i86",
        "bytes": object_path.stat().st_size,
        "sha256": object_hash,
        "seconds": 0.001,
        "log": str(log_path),
        "log_bytes": log_path.stat().st_size,
        "log_sha256": log_hash,
        "disassembly_bytes": disassembly_path.stat().st_size,
        "disassembly_sha256": disassembly_hash,
        "reason": "",
    })

summary = {
    "total": len(rows),
    "passed": len(rows),
    "failed": 0,
    "manifest": str(args.out / "manifest.tsv"),
    "failures": str(args.out / "failures.json"),
    "provenance": str(args.out / "provenance.json"),
}
if mode == "bad-summary-path":
    summary["manifest"] = str(args.out / "forged.tsv")
(args.out / "summary.json").write_text(
    json.dumps(summary) + "\n", encoding="utf-8"
)
(args.out / "failures.json").write_text("[]\n", encoding="utf-8")
with (args.out / "manifest.tsv").open("w", encoding="utf-8", newline="") as stream:
    writer = csv.DictWriter(stream, fieldnames=fieldnames, delimiter="\t")
    writer.writeheader()
    writer.writerows(rows)
'''
            ),
            encoding="utf-8",
        )


if __name__ == "__main__":
    unittest.main()
