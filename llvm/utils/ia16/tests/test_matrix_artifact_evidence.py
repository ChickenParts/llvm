#!/usr/bin/env python3
"""Regression tests for IA-16 compiler-matrix artifact evidence."""
from __future__ import annotations

import csv
import hashlib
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
VERIFIER_PATH = REPO_ROOT / "llvm/utils/ia16/_ia16_release_acceptance.py"
TEST_MATRIX = {
    "cpus": ["8086"],
    "models": ["tiny"],
    "optimizations": ["-O0"],
    "debug_levels": ["none"],
    "formats": ["elf"],
    "float_modes": ["default"],
}


def load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


@unittest.skipUnless(shutil.which("bash"), "requires bash for fake LLVM tools")
class MatrixArtifactEvidenceTests(unittest.TestCase):
    def setUp(self) -> None:
        self.verifier = load_module("ia16_release_evidence_test", VERIFIER_PATH)
        original = self.verifier.MATRIX, self.verifier.MATRIX_CELLS
        self.verifier.MATRIX = TEST_MATRIX
        self.verifier.MATRIX_CELLS = 1
        self.addCleanup(self._restore_matrix, original)

    def _restore_matrix(self, original: tuple[object, object]) -> None:
        self.verifier.MATRIX, self.verifier.MATRIX_CELLS = original

    def _run_matrix(
        self, root: Path, *, assembly_instruction: str = "nop"
    ) -> tuple[Path, subprocess.CompletedProcess[str]]:
        source = root / "matrix-smoke.c"
        source.write_text("void matrix_entry(void) {}\n", encoding="utf-8")
        bin_dir = root / "bin"
        bin_dir.mkdir()
        self._write_fake_tools(bin_dir, assembly_instruction)
        output = root / "matrix"
        environment = os.environ.copy()
        environment.update(
            {
                "IA16_MATRIX_SOURCE": str(source),
                "IA16_MATRIX_OUT": str(output),
                "IA16_MATRIX_CPUS": "8086",
                "IA16_MATRIX_MODELS": "tiny",
                "IA16_MATRIX_OPT_LEVELS": "-O0",
                "IA16_MATRIX_DEBUG_LEVELS": "none",
                "IA16_MATRIX_FORMATS": "elf",
                "IA16_MATRIX_FLOAT_MODES": "default",
                "IA16_MATRIX_KEEP_OBJECTS": "1",
                "IA16_MATRIX_ALLOW_EXISTING": "0",
            }
        )
        result = subprocess.run(
            [sys.executable, str(RUNNER_PATH), str(bin_dir)],
            cwd=REPO_ROOT,
            env=environment,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            check=False,
        )
        return output, result

    def _create_matrix(self, root: Path) -> Path:
        output, result = self._run_matrix(root)
        self.assertEqual(result.returncode, 0, result.stdout)
        return output

    @staticmethod
    def _read_rows(output: Path) -> tuple[list[str], list[dict[str, str]]]:
        with (output / "manifest.tsv").open(
            "r", encoding="utf-8", newline=""
        ) as stream:
            reader = csv.DictReader(stream, delimiter="\t")
            return list(reader.fieldnames or ()), list(reader)

    @staticmethod
    def _write_rows(
        output: Path, fieldnames: list[str], rows: list[dict[str, str]]
    ) -> None:
        with (output / "manifest.tsv").open(
            "w", encoding="utf-8", newline=""
        ) as stream:
            writer = csv.DictWriter(stream, fieldnames=fieldnames, delimiter="\t")
            writer.writeheader()
            writer.writerows(rows)

    @staticmethod
    def _digest(path: Path) -> str:
        return hashlib.sha256(path.read_bytes()).hexdigest()

    def test_producer_records_verifiable_evidence_for_every_artifact(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = self._create_matrix(Path(directory))
            provenance = json.loads(
                (output / "provenance.json").read_text(encoding="utf-8")
            )
            self.assertEqual(provenance["schema"], 3)
            self.assertIn("llvm-mc", provenance["tools"])

            _, rows = self._read_rows(output)
            self.assertEqual(len(rows), 1)
            row = rows[0]
            cell = row["cell"]
            artifacts = (
                (output / "objects" / f"{cell}.o", None, "bytes", "sha256"),
                (
                    output / "logs" / f"{cell}.log",
                    "log",
                    "log_bytes",
                    "log_sha256",
                ),
                (
                    output / "disassembly" / f"{cell}.txt",
                    "disassembly",
                    "disassembly_bytes",
                    "disassembly_sha256",
                ),
                (
                    output / "assembly" / f"{cell}.s",
                    "assembly",
                    "assembly_bytes",
                    "assembly_sha256",
                ),
                (
                    output / "cpu-audit" / f"{cell}.log",
                    "cpu_audit",
                    "cpu_audit_bytes",
                    "cpu_audit_sha256",
                ),
            )
            for path, path_field, size_field, hash_field in artifacts:
                self.assertTrue(path.is_file(), path)
                if path_field:
                    self.assertEqual(Path(row[path_field]).resolve(), path.resolve())
                self.assertEqual(int(row[size_field]), path.stat().st_size)
                self.assertEqual(row[hash_field], self._digest(path))

            audit_log = (output / "cpu-audit" / f"{cell}.log").read_text(
                encoding="utf-8"
            )
            self.assertIn("assembly emission", audit_log)
            self.assertIn("-march=8086", audit_log)
            self.assertIn("CPU-floor reassembly", audit_log)
            self.assertIn("-mcpu=8086", audit_log)

            notes: list[str] = []
            verifier = object.__new__(self.verifier.Run)
            self.assertTrue(verifier._verify_matrix_rows(output, notes), notes)

    def test_verifier_binds_llvm_mc_to_the_selected_build(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = self._create_matrix(Path(directory))
            provenance = json.loads(
                (output / "provenance.json").read_text(encoding="utf-8")
            )
            verifier = object.__new__(self.verifier.Run)
            verifier.build = output.parent
            notes: list[str] = []
            self.assertTrue(
                verifier._verify_tool_provenance(provenance, notes), notes
            )

            llvm_mc = output.parent / "bin/llvm-mc"
            llvm_mc.write_text(
                llvm_mc.read_text(encoding="utf-8") + "# tampered\n",
                encoding="utf-8",
            )
            notes = []
            self.assertFalse(
                verifier._verify_tool_provenance(provenance, notes), notes
            )
            self.assertTrue(
                any("llvm-mc hash does not match" in note for note in notes), notes
            )

    def test_cpu_floor_reassembly_rejects_386_opcode_without_32_bit_registers(
        self,
    ) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output, result = self._run_matrix(
                Path(directory), assembly_instruction="sete %al"
            )
            self.assertEqual(result.returncode, 1, result.stdout)
            _, rows = self._read_rows(output)
            self.assertEqual(len(rows), 1)
            row = rows[0]
            self.assertEqual(row["status"], "failed")
            self.assertIn("llvm-mc CPU-floor audit exited 1", row["reason"])
            self.assertNotIn("32-bit or FS/GS registers", row["reason"])
            audit_log = Path(row["cpu_audit"]).read_text(encoding="utf-8")
            self.assertIn("instruction requires 80386", audit_log)

    def test_verifier_rejects_tampered_or_non_finite_evidence(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = self._create_matrix(Path(directory))
            fieldnames, rows = self._read_rows(output)
            original = {key: value for key, value in rows[0].items()}
            cases = (
                (
                    "log hash",
                    "log_sha256",
                    "f" * 64,
                    "recorded log hash does not match artifact",
                ),
                (
                    "disassembly hash",
                    "disassembly_sha256",
                    "f" * 64,
                    "recorded disassembly hash does not match artifact",
                ),
                (
                    "assembly hash",
                    "assembly_sha256",
                    "f" * 64,
                    "recorded assembly hash does not match artifact",
                ),
                (
                    "CPU audit hash",
                    "cpu_audit_sha256",
                    "f" * 64,
                    "recorded CPU audit hash does not match artifact",
                ),
                (
                    "log size",
                    "log_bytes",
                    "1",
                    "recorded log size does not match artifact",
                ),
                (
                    "disassembly path",
                    "disassembly",
                    original["log"],
                    "disassembly path does not match the matrix output",
                ),
                (
                    "CPU audit path",
                    "cpu_audit",
                    original["log"],
                    "CPU audit path does not match the matrix output",
                ),
                ("elapsed time", "seconds", "nan", "invalid elapsed time"),
            )
            verifier = object.__new__(self.verifier.Run)
            for name, field, value, expected_note in cases:
                with self.subTest(name=name):
                    tampered = [{key: item for key, item in original.items()}]
                    tampered[0][field] = value
                    self._write_rows(output, fieldnames, tampered)
                    notes: list[str] = []
                    self.assertFalse(
                        verifier._verify_matrix_rows(output, notes), notes
                    )
                    self.assertTrue(
                        any(expected_note in note for note in notes), notes
                    )

    @staticmethod
    def _write_fake_tools(bin_dir: Path, assembly_instruction: str) -> None:
        clang = f'''#!/usr/bin/env bash
if [[ ${{1:-}} == --version ]]; then echo 'fake clang'; exit 0; fi
output=
cpu=
emit_assembly=0
while (($#)); do
  case $1 in
    -mcpu=*) echo "error: Clang requires -march" >&2; exit 2 ;;
    -march=*) cpu=${{1#-march=}} ;;
  esac
  if [[ $1 == -o ]]; then output=$2; shift 2; continue; fi
  if [[ $1 == -S ]]; then emit_assembly=1; fi
  shift
done
[[ -n $output && $cpu == 8086 ]] || exit 2
if ((emit_assembly)); then
  cat > "$output" <<'EOF'
.text
matrix_entry:
  {assembly_instruction}
EOF
else
  printf object > "$output"
fi
'''
        llvm_mc = r'''#!/usr/bin/env bash
if [[ ${1:-} == --version ]]; then echo 'fake llvm-mc'; exit 0; fi
cpu=
input=
for argument in "$@"; do
  case $argument in
    -mcpu=*) cpu=${argument#-mcpu=} ;;
    -march=*) echo "error: llvm-mc requires -mcpu" >&2; exit 2 ;;
    -*) ;;
    *) input=$argument ;;
  esac
done
[[ -n $cpu && -n $input && -f $input ]] || exit 2
if [[ $cpu != 80386 ]] && grep -Eq '^[[:space:]]*sete[[:space:]]+%al' "$input"; then
  echo 'error: instruction requires 80386'
  exit 1
fi
exit 0
'''
        objdump = r'''#!/usr/bin/env bash
if [[ ${1:-} == --version ]]; then echo 'fake llvm-objdump'; exit 0; fi
if [[ $1 == --file-headers ]]; then
  echo 'file format elf32-i386'
  exit 0
fi
if [[ $1 == -d ]]; then
  echo '0000 <matrix_entry>:'
  echo '  0: nop'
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
