#!/usr/bin/env python3
"""Test actual matrix option/format contracts without claiming compiler coverage."""
from __future__ import annotations

import ast
import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[4]


def load(name, relative):
    spec = importlib.util.spec_from_file_location(name, ROOT / relative)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def assigned_list(name):
    tree = ast.parse((ROOT / 'ia16-tests/run-matrix.py').read_text())
    matches = [node.value for node in ast.walk(tree)
               if isinstance(node, ast.Assign)
               and any(isinstance(t, ast.Name) and t.id == name
                       for t in node.targets)]
    if len(matches) != 1 or not isinstance(matches[0], ast.List):
        raise AssertionError(f'expected one list assignment for {name}')
    return matches[0].elts


def cpu_options(elements):
    return [ast.unparse(node) for node in elements
            if isinstance(node, ast.JoinedStr)
            and any(isinstance(v, ast.Constant)
                    and isinstance(v.value, str)
                    and v.value.startswith(('-march=', '-mcpu='))
                    for v in node.values)]


class CPUOptionContractTests(unittest.TestCase):
    def test_clang_uses_march(self):
        self.assertEqual(cpu_options(assigned_list('driver_flags')),
                         ["f'-march={cpu}'"])

    def test_mc_audit_keeps_mcpu(self):
        self.assertEqual(cpu_options(assigned_list('audit_command')),
                         ["f'-mcpu={cpu}'"])

    def test_matrix_and_verifier_require_gnu_elf_identity(self):
        matrix = load('ia16_cpu_contract_matrix', 'ia16-tests/run-matrix.py')
        verifier = load('ia16_cpu_contract_verifier',
                        'llvm/utils/ia16/_ia16_release_acceptance.py')
        self.assertEqual(matrix.FORMAT_CONFIG['elf'],
                         ('ia16-none-elf', 'elf', 'elf32-i386'))
        self.assertEqual(verifier.OBJECT_FORMATS['elf'], 'elf32-i386')
        self.assertEqual(matrix.FORMAT_CONFIG['omf'][2], 'omf-i86')
        self.assertEqual(verifier.OBJECT_FORMATS['omf'], 'omf-i86')

    def test_llc_uses_registered_abi_option(self):
        for relative in ('data-layout-alignment.ll', 'far-call-address-spaces.ll'):
            with self.subTest(file=relative):
                text = (ROOT / 'llvm/test/CodeGen/X86/ia16' / relative).read_text()
                runs = '\n'.join(line for line in text.splitlines()
                                 if line.startswith('; RUN:'))
                self.assertIn('-target-abi=', runs)
                self.assertNotIn('-mabi=', runs)

    def test_clang_lit_cpu_options_are_not_mc_options(self):
        for directory in ('clang/test/Driver', 'clang/test/CodeGen/X86'):
            for path in (ROOT / directory).glob('ia16-*.c'):
                for number, line in enumerate(path.read_text().splitlines(), 1):
                    if line.startswith('// RUN:') and '%clang ' in line:
                        with self.subTest(file=str(path), line=number):
                            self.assertNotIn('-mcpu=', line)

    def test_verifier_rejects_legacy_elf_identity(self):
        fixtures = load('ia16_legacy_format_fixtures',
                        'llvm/utils/ia16/tests/test_matrix_artifact_evidence.py')
        case = fixtures.MatrixArtifactEvidenceTests(
            'test_producer_records_verifiable_evidence_for_every_artifact')
        case.setUp()
        try:
            with tempfile.TemporaryDirectory() as directory:
                output = case._create_matrix(Path(directory))
                fields, rows = case._read_rows(output)
                rows[0]['object_format'] = 'elf32-ia16'
                case._write_rows(output, fields, rows)
                verifier = object.__new__(case.verifier.Run)
                notes = []
                self.assertFalse(verifier._verify_matrix_rows(output, notes))
                self.assertTrue(any('object_format' in note and 'elf32-i386' in note
                                    for note in notes), notes)
        finally:
            case.doCleanups()

    def test_fake_tools_reject_swapped_cpu_options(self):
        # These are test doubles, not evidence of a real compiler run. Their
        # negative checks prevent the former permissive fake from hiding bad
        # command construction in the artifact-evidence integration tests.
        fixtures = load('ia16_cpu_contract_fixtures',
                        'llvm/utils/ia16/tests/test_matrix_artifact_evidence.py')
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            fixtures.MatrixArtifactEvidenceTests._write_fake_tools(root, 'nop')
            source = root / 'in.s'
            source.write_text('.text\nnop\n')
            clang = root / 'clang'
            output = root / 'out.o'
            result = subprocess.run(
                [str(clang), '-mcpu=8086', '-c', str(source), '-o', str(output)],
                capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('Clang requires -march', result.stderr)
            self.assertFalse(output.exists())
            result = subprocess.run(
                [str(clang), '-march=8086', '-c', str(source), '-o', str(output)],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertTrue(output.exists())
            result = subprocess.run(
                [str(root / 'llvm-mc'), '-march=8086', '-filetype=null', str(source)],
                capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('llvm-mc requires -mcpu', result.stderr)
            result = subprocess.run(
                [str(root / 'llvm-mc'), '-mcpu=8086', '-filetype=null', str(source)],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == '__main__':
    unittest.main()
