#!/usr/bin/env python3
"""Unit tests for the standalone IA-16 compiler-matrix runner."""
from __future__ import annotations

import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
RUNNER_PATH = REPO_ROOT / "ia16-tests/run-matrix.py"
WRAPPER_PATH = REPO_ROOT / "ia16-tests/run-matrix.sh"
SOURCE_PATH = REPO_ROOT / "ia16-tests/matrix-smoke.c"


def load_runner():
    spec = importlib.util.spec_from_file_location("ia16_run_matrix", RUNNER_PATH)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


class MatrixRunnerTests(unittest.TestCase):
    def setUp(self) -> None:
        self.runner = load_runner()

    def test_dimension_parsing_and_validation(self) -> None:
        self.assertTrue(RUNNER_PATH.is_file())
        self.assertTrue(WRAPPER_PATH.is_file())
        self.assertTrue(SOURCE_PATH.is_file())

        old = os.environ.get("IA16_MATRIX_CPUS")
        try:
            os.environ["IA16_MATRIX_CPUS"] = '8086 "80186"'
            self.assertEqual(
                self.runner.env_words("IA16_MATRIX_CPUS", ("80386",)),
                ("8086", "80186"),
            )
            self.runner.validate_values(
                "CPU values", ("8086", "80386"), set(self.runner.DEFAULT_CPUS)
            )
            with self.assertRaises(ValueError):
                self.runner.validate_values(
                    "CPU values", ("80486",), set(self.runner.DEFAULT_CPUS)
                )
        finally:
            if old is None:
                os.environ.pop("IA16_MATRIX_CPUS", None)
            else:
                os.environ["IA16_MATRIX_CPUS"] = old

    @unittest.skipUnless(shutil.which("bash"), "requires bash for fake LLVM tools")
    def test_reduced_matrix_and_pre386_opcode_audit(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            fake_bin = root / "bin"
            fake_bin.mkdir()
            self._write_fake_tools(fake_bin, forbidden_register=False)

            output = root / "pass"
            result = self._run_matrix(fake_bin, output)
            self.assertEqual(result.returncode, 0, result.stdout)
            summary = json.loads((output / "summary.json").read_text(encoding="utf-8"))
            self.assertEqual(summary["total"], 4)
            self.assertEqual(summary["passed"], 4)
            self.assertEqual(summary["failed"], 0)
            self.assertEqual(
                len((output / "manifest.tsv").read_text(encoding="utf-8").splitlines()),
                5,
            )

            repeated = self._run_matrix(fake_bin, output)
            self.assertEqual(repeated.returncode, 2)
            self.assertIn("output directory is not empty", repeated.stdout)

            self._write_fake_tools(fake_bin, forbidden_register=True)
            failed_output = root / "fail"
            failed = self._run_matrix(
                fake_bin,
                failed_output,
                formats="elf",
                float_modes="default",
            )
            self.assertEqual(failed.returncode, 1, failed.stdout)
            failures = json.loads(
                (failed_output / "failures.json").read_text(encoding="utf-8")
            )
            self.assertEqual(len(failures), 1)
            self.assertIn("pre-386 output", failures[0]["reason"])

    def _run_matrix(
        self,
        fake_bin: Path,
        output: Path,
        *,
        formats: str = "elf omf",
        float_modes: str = "default soft",
    ) -> subprocess.CompletedProcess[str]:
        environment = os.environ.copy()
        environment.update(
            {
                "IA16_MATRIX_SOURCE": str(SOURCE_PATH),
                "IA16_MATRIX_OUT": str(output),
                "IA16_MATRIX_CPUS": "8086",
                "IA16_MATRIX_MODELS": "tiny",
                "IA16_MATRIX_OPT_LEVELS": "-O0",
                "IA16_MATRIX_DEBUG_LEVELS": "none",
                "IA16_MATRIX_FORMATS": formats,
                "IA16_MATRIX_FLOAT_MODES": float_modes,
            }
        )
        return subprocess.run(
            [sys.executable, str(RUNNER_PATH), str(fake_bin)],
            cwd=REPO_ROOT,
            env=environment,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            check=False,
        )

    def _write_fake_tools(self, bin_dir: Path, *, forbidden_register: bool) -> None:
        clang = r'''#!/usr/bin/env bash
if [[ ${1:-} == --version ]]; then echo 'fake clang'; exit 0; fi
output=
while (($#)); do
  if [[ $1 == -o ]]; then output=$2; shift 2; continue; fi
  shift
done
[[ -n $output ]] || exit 2
printf object > "$output"
'''
        disassembly = "  0: mov %eax, %ebx" if forbidden_register else "  0: nop"
        objdump = f'''#!/usr/bin/env bash
if [[ ${{1:-}} == --version ]]; then echo 'fake llvm-objdump'; exit 0; fi
if [[ $1 == --file-headers ]]; then
  case $2 in *-omf-*.o) echo 'file format omf-i86';; *) echo 'file format elf32-ia16';; esac
  exit 0
fi
if [[ $1 == -d ]]; then
  echo '0000 <matrix_entry>:'
  echo '{disassembly}'
  exit 0
fi
exit 2
'''
        nm = r'''#!/usr/bin/env bash
if [[ ${1:-} == --version ]]; then echo 'fake llvm-nm'; exit 0; fi
echo '0000 T matrix_entry'
'''
        for name, content in (
            ("clang", clang),
            ("llvm-objdump", objdump),
            ("llvm-nm", nm),
        ):
            path = bin_dir / name
            path.write_text(textwrap.dedent(content), encoding="utf-8")
            path.chmod(0o755)


if __name__ == "__main__":
    unittest.main()
