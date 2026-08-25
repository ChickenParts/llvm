#!/usr/bin/env python3
from __future__ import annotations

import importlib.util
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]


def load_script(name: str, relative: str):
    path = ROOT / relative
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


class RetroMatrixTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.matrix = load_script(
            "ia16_retro_matrix", "ia16-tests/run-retro-matrix.py"
        )
        cls.release = load_script(
            "ia16_retro_release",
            "llvm/utils/ia16/run-retro-release-acceptance.py",
        )

    def test_default_cpu_set_reaches_pentium_mmx(self) -> None:
        self.assertEqual(
            self.matrix.RETRO_CPUS,
            (
                "8086",
                "80186",
                "80286",
                "80386",
                "80486",
                "80586",
                "pentium-mmx",
            ),
        )
        self.assertEqual(self.matrix._base.DEFAULT_CPUS, self.matrix.RETRO_CPUS)

    def test_retro_dogfood_headers_exist(self) -> None:
        self.assertEqual(
            self.matrix._SYSTEM_DOGFOOD_HEADER.name,
            "matrix-pentium-dogfood.h",
        )
        self.assertEqual(
            self.matrix._MMX_DOGFOOD_HEADER.name, "matrix-mmx-dogfood.h"
        )
        self.assertTrue(self.matrix._SYSTEM_DOGFOOD_HEADER.is_file())
        self.assertTrue(self.matrix._MMX_DOGFOOD_HEADER.is_file())

    def test_clang_mmx_floor_keeps_exact_cpu_identity(self) -> None:
        system_header = str(self.matrix._SYSTEM_DOGFOOD_HEADER)
        mmx_header = str(self.matrix._MMX_DOGFOOD_HEADER)
        command = ["/tmp/bin/clang", "-mcpu=pentium-mmx", "-O2", "-c", "x.c"]
        self.matrix.augment_clang_command(command)
        self.assertEqual(command[1], "-mcpu=pentium-mmx")
        self.assertEqual(
            command[2:8],
            [
                "-DIA16_MATRIX_USE_PENTIUM=1",
                "-include",
                system_header,
                "-DIA16_MATRIX_USE_MMX=1",
                "-include",
                mmx_header,
            ],
        )
        self.assertNotIn("-mmmx", command)

        underscore = ["clang.exe", "-mcpu=pentium_mmx", "-c", "x.c"]
        self.matrix.augment_clang_command(underscore)
        self.assertEqual(underscore[1], "-mcpu=pentium_mmx")
        self.assertEqual(
            underscore[2:8],
            [
                "-DIA16_MATRIX_USE_PENTIUM=1",
                "-include",
                system_header,
                "-DIA16_MATRIX_USE_MMX=1",
                "-include",
                mmx_header,
            ],
        )
        self.assertNotIn("-mmmx", underscore)

        soft = [
            "clang",
            "-mcpu=pentium-mmx",
            "-msoft-float",
            "-c",
            "x.c",
        ]
        self.matrix.augment_clang_command(soft)
        self.assertEqual(
            soft,
            [
                "clang",
                "-mcpu=pentium-mmx",
                "-DIA16_MATRIX_USE_PENTIUM=1",
                "-include",
                system_header,
                "-msoft-float",
                "-c",
                "x.c",
            ],
        )

        scalar = ["clang", "-mcpu=80586", "-c", "x.c"]
        self.matrix.augment_clang_command(scalar)
        self.assertEqual(
            scalar,
            [
                "clang",
                "-mcpu=80586",
                "-DIA16_MATRIX_USE_PENTIUM=1",
                "-include",
                system_header,
                "-c",
                "x.c",
            ],
        )

        assembler = ["llvm-mc", "-mcpu=pentium-mmx", "x.s"]
        self.matrix.augment_clang_command(assembler)
        self.assertEqual(assembler, ["llvm-mc", "-mcpu=pentium-mmx", "x.s"])

    def test_existing_retro_inputs_are_not_duplicated(self) -> None:
        system_header = str(self.matrix._SYSTEM_DOGFOOD_HEADER)
        mmx_header = str(self.matrix._MMX_DOGFOOD_HEADER)
        command = [
            "clang",
            "-mcpu=pentium-mmx",
            "-DIA16_MATRIX_USE_PENTIUM=1",
            "-include",
            system_header,
            "-DIA16_MATRIX_USE_MMX=1",
            "-include",
            mmx_header,
            "-c",
            "x.c",
        ]
        self.matrix.augment_clang_command(command)
        self.assertEqual(command.count("-DIA16_MATRIX_USE_PENTIUM=1"), 1)
        self.assertEqual(command.count("-DIA16_MATRIX_USE_MMX=1"), 1)
        self.assertEqual(command.count(system_header), 1)
        self.assertEqual(command.count(mmx_header), 1)
        self.assertEqual(command.count("-include"), 2)

    def test_retro_release_matrix_has_2520_cells(self) -> None:
        self.assertEqual(self.release.RETRO_CPUS[-2:], ["80586", "pentium-mmx"])
        self.assertEqual(self.release.core.MATRIX_CELLS, 2520)
        self.assertEqual(self.release.implementation.MATRIX_CELLS, 2520)

    def test_explicit_matrix_script_is_preserved(self) -> None:
        self.assertTrue(
            self.release._has_matrix_script(["--matrix-script", "x.py"])
        )
        self.assertTrue(
            self.release._has_matrix_script(["--matrix-script=x.py"])
        )
        self.assertFalse(self.release._has_matrix_script(["--broad"]))


if __name__ == "__main__":
    unittest.main()
