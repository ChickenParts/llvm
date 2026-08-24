#!/usr/bin/env python3
'''Unit tests for the combined IA-16 release acceptance wrapper.'''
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
        self._git("init")
        self._git("config", "user.name", "IA16 Test")
        self._git("config", "user.email", "ia16-test@example.invalid")
        self._git("checkout", "-b", "acceptance-test")
        self._git("add", ".")
        self._git("commit", "-m", "test fixture")
        self.head = self._git("rev-parse", "HEAD").strip()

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

    def test_combines_pinned_harness_and_full_matrix_evidence(self) -> None:
        report = self.root / "release"
        result = self.wrapper.main(self._arguments(report))
        self.assertEqual(result, 0)

        manifest = json.loads(
            (report / "release-manifest.json").read_text(encoding="utf-8")
        )
        self.assertEqual(manifest["status"], "passed")
        self.assertEqual(manifest["expected_head"], self.head)
        self.assertEqual(manifest["matrix_cell_count"], 1440)
        self.assertEqual(
            manifest["checkouts"]["initial"],
            manifest["checkouts"]["matrix"],
        )
        self.assertTrue(all(check["status"] == "passed" for check in manifest["checks"]))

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
        clean = next(
            check for check in manifest["checks"] if check["name"] == "clean checkout"
        )
        self.assertEqual(clean["status"], "failed")

    def test_rejects_reduced_matrix_even_when_child_exits_zero(self) -> None:
        report = self.root / "reduced-release"
        old = os.environ.get("FAKE_MATRIX_TOTAL")
        os.environ["FAKE_MATRIX_TOTAL"] = "1"
        try:
            result = self.wrapper.main(self._arguments(report))
        finally:
            if old is None:
                os.environ.pop("FAKE_MATRIX_TOTAL", None)
            else:
                os.environ["FAKE_MATRIX_TOTAL"] = old
        self.assertEqual(result, 1)
        manifest = json.loads(
            (report / "release-manifest.json").read_text(encoding="utf-8")
        )
        matrix = next(
            check for check in manifest["checks"] if check["name"] == "full compiler matrix"
        )
        self.assertEqual(matrix["status"], "failed")
        self.assertIn("expected 1440", matrix["note"])

    def _write_fake_harness(self) -> None:
        self.harness.write_text(
            textwrap.dedent(
                r'''#!/usr/bin/env python3
import argparse
import hashlib
import json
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
(args.report_dir / "provenance.json").write_text("{}\n", encoding="utf-8")
archive = args.report_dir.parent / f"{args.report_dir.name}.tar.gz"
with tarfile.open(archive, "w:gz") as output:
    output.add(args.report_dir, arcname=args.report_dir.name)
digest = hashlib.sha256(archive.read_bytes()).hexdigest()
archive.with_name(f"{archive.name}.sha256").write_text(
    f"{digest}  {archive.name}\n", encoding="utf-8"
)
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
import json
import os
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("bin_dir")
parser.add_argument("--out", type=Path, required=True)
parser.add_argument("--timeout")
args = parser.parse_args()
args.out.mkdir(parents=True)
total = int(os.environ.get("FAKE_MATRIX_TOTAL", "1440"))
dimensions = {
    "cpus": ["8086", "80186", "80286", "80386"],
    "models": ["tiny", "small", "medium", "compact", "large"],
    "optimizations": ["-O0", "-O1", "-O2", "-O3", "-Os", "-Oz"],
    "debug_levels": ["none", "line", "full"],
    "formats": ["elf", "omf"],
    "float_modes": ["default", "soft"],
}
source = Path.cwd() / "ia16-tests/matrix-smoke.c"
provenance = {
    "schema": 1,
    "source": str(source.resolve()),
    "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
    "dimensions": dimensions,
    "cell_count": total,
    "tools": {
        name: {"sha256": "0" * 64}
        for name in ("clang", "llvm-objdump", "llvm-nm")
    },
}
(args.out / "provenance.json").write_text(
    json.dumps(provenance) + "\n", encoding="utf-8"
)
summary = {"total": total, "passed": total, "failed": 0}
(args.out / "summary.json").write_text(
    json.dumps(summary) + "\n", encoding="utf-8"
)
(args.out / "failures.json").write_text("[]\n", encoding="utf-8")
with (args.out / "manifest.tsv").open("w", encoding="utf-8", newline="") as stream:
    writer = csv.DictWriter(stream, fieldnames=("cell", "status"), delimiter="\t")
    writer.writeheader()
    for index in range(total):
        writer.writerow({"cell": f"cell-{index}", "status": "passed"})
'''
            ),
            encoding="utf-8",
        )


if __name__ == "__main__":
    unittest.main()
