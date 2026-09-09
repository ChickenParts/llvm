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
        self.assertEqual(
            self.runner.DEFAULT_CPUS,
            ("8086", "80186", "80286", "80386", "80486"),
        )
        self.assertEqual(
            self.runner.PRE386_CPUS,
            frozenset(("8086", "80186", "80286", "v20", "v30")),
        )

        old = os.environ.get("IA16_MATRIX_CPUS")
        try:
            os.environ["IA16_MATRIX_CPUS"] = '8086 "80186"'
            self.assertEqual(
                self.runner.env_words("IA16_MATRIX_CPUS", ("80386",)),
                ("8086", "80186"),
            )
            self.runner.validate_values(
                "CPU values",
                ("8086", "80386", "80486"),
                set(self.runner.DEFAULT_CPUS),
            )
            with self.assertRaises(ValueError):
                self.runner.validate_values(
                    "CPU values", ("80586",), set(self.runner.DEFAULT_CPUS)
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

            allowed_output = root / "pass-80486"
            allowed = self._run_matrix(
                fake_bin,
                allowed_output,
                cpus="80486",
                formats="elf",
                float_modes="default",
            )
            self.assertEqual(allowed.returncode, 0, allowed.stdout)
            allowed_summary = json.loads(
                (allowed_output / "summary.json").read_text(encoding="utf-8")
            )
            self.assertEqual(allowed_summary["total"], 1)
            self.assertEqual(allowed_summary["passed"], 1)

    def _run_matrix(
        self,
        fake_bin: Path,
        output: Path,
        *,
        cpus: str = "8086",
        formats: str = "elf omf",
        float_modes: str = "default soft",
    ) -> subprocess.CompletedProcess[str]:
        environment = os.environ.copy()
        environment.update(
            {
                "IA16_MATRIX_SOURCE": str(SOURCE_PATH),
                "IA16_MATRIX_OUT": str(output),
                "IA16_MATRIX_CPUS": cpus,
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
emit_assembly=0
while (($#)); do
  if [[ $1 == -o ]]; then output=$2; shift 2; continue; fi
  if [[ $1 == -S ]]; then emit_assembly=1; fi
  shift
done
[[ -n $output ]] || exit 2
if ((emit_assembly)); then
  cat > "$output" <<'EOF'
.text
matrix_entry:
  nop
EOF
else
  printf object > "$output"
fi
'''
        llvm_mc = r'''#!/usr/bin/env bash
if [[ ${1:-} == --version ]]; then echo 'fake llvm-mc'; exit 0; fi
input=
for argument in "$@"; do
  case $argument in
    -*) ;;
    *) input=$argument ;;
  esac
done
[[ -n $input && -f $input ]] || exit 2
exit 0
'''
        disassembly = "  0: mov %eax, %ebx" if forbidden_register else "  0: nop"
        objdump = f'''#!/usr/bin/env bash
if [[ ${{1:-}} == --version ]]; then echo 'fake llvm-objdump'; exit 0; fi
if [[ $1 == --file-headers ]]; then
  case $2 in *-omf-*.o) echo 'file format omf-i86';; *) echo 'file format elf32-i386';; esac
  exit 0
fi
if [[ $1 == -d ]]; then
  # EM_386 identifies the ELF container, not the instruction operand size.
  # Model its normal 32-bit default unless the runner explicitly selects IA16.
  if [[ " $* " != *" --triple=ia16 "* ]]; then
    echo '  0: mov %eax, %ebx'
    exit 0
  fi
  [[ " $* " == *" --mcpu="* ]] || exit 2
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
            ("llvm-mc", llvm_mc),
            ("llvm-objdump", objdump),
            ("llvm-nm", nm),
        ):
            path = bin_dir / name
            path.write_text(textwrap.dedent(content), encoding="utf-8")
            path.chmod(0o755)


if __name__ == "__main__":
    unittest.main()
