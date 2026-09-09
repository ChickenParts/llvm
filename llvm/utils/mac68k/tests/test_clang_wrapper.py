#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import importlib.util
from importlib.machinery import SourceFileLoader
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODULE_PATH = ROOT / "mac68k-clang"
LOADER = SourceFileLoader(
    "mac68k_clang_wrapper", str(MODULE_PATH)
)
SPEC = importlib.util.spec_from_loader(
    LOADER.name, LOADER
)
assert SPEC is not None
wrapper = importlib.util.module_from_spec(SPEC)
LOADER.exec_module(wrapper)


class ClangWrapperTests(unittest.TestCase):
    @staticmethod
    def _runtime(root: pathlib.Path) -> pathlib.Path:
        runtime = root / "runtime"
        runtime.mkdir()
        include = runtime / "include"
        include.mkdir()
        required = (
            "crt0.s",
            "runtime.s",
            "cxxabi.c",
            "int64.c",
            "bitops.c",
            "fpconv.c",
            "fpcompare.c",
            "softfloat.c",
            "softdouble.c",
            "overflow.c",
            "mac68k.ld",
            "mac68k_applesingle.py",
            "mac68k_binhex.py",
            "mac68k_resources.py",
            "mac68k_rez.py",
            "llvm_mac68k_pack.py",
            "mac68k_verify.py",
        )
        for name in required:
            (runtime / name).write_text("\n", encoding="utf-8")
        for name in ("MacTypes.h", "MacTraps.h"):
            (include / name).write_text("\n", encoding="utf-8")
        return runtime

    def test_split_wrapper_args_accepts_repeatable_sources(self) -> None:
        options, clang_args = wrapper._split_wrapper_args(
            [
                "--mac68k-input-resource-source",
                "One.r",
                "--mac68k-input-resource-source=Two.r",
                "main.c",
            ]
        )
        self.assertEqual(
            options.mac68k_input_resource_source,
            ["One.r", "Two.r"],
        )
        self.assertEqual(clang_args, ["main.c"])

    def test_split_wrapper_args_accepts_binhex(self) -> None:
        options, clang_args = wrapper._split_wrapper_args(
            ["--mac68k-format", "binhex", "main.c"]
        )
        self.assertEqual(options.mac68k_format, "binhex")
        self.assertEqual(clang_args, ["main.c"])

    def test_runtime_check_covers_all_language_modules(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            runtime = self._runtime(root)
            with mock.patch.dict(
                wrapper.os.environ,
                {"MAC68K_RUNTIME_DIR": str(runtime)},
            ):
                self.assertEqual(
                    wrapper._runtime_dir(ROOT / "mac68k-clang"),
                    runtime,
                )
                (runtime / "softfloat.c").unlink()
                with self.assertRaisesRegex(
                    wrapper.DriverError, "softfloat.c"
                ):
                    wrapper._runtime_dir(ROOT / "mac68k-clang")

    def test_compile_only_rejects_resource_sources(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            runtime = self._runtime(root)
            with (
                mock.patch.dict(
                    wrapper.os.environ,
                    {"MAC68K_RUNTIME_DIR": str(runtime)},
                ),
                mock.patch.object(
                    wrapper, "_tool", return_value="clang-test"
                ),
                mock.patch.object(wrapper, "_run") as run,
            ):
                with self.assertRaisesRegex(
                    wrapper.DriverError, "final-link option"
                ):
                    wrapper.main(
                        [
                            "--mac68k-input-resource-source",
                            "Resources.r",
                            "-c",
                            "main.c",
                            "-o",
                            "main.o",
                        ]
                    )
                run.assert_not_called()

    def test_final_link_compiles_language_runtime_and_resources(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            runtime = self._runtime(root)
            commands: list[list[str]] = []
            with (
                mock.patch.dict(
                    wrapper.os.environ,
                    {"MAC68K_RUNTIME_DIR": str(runtime)},
                ),
                mock.patch.object(
                    wrapper, "_tool", return_value="clang-test"
                ),
                mock.patch.object(
                    wrapper,
                    "_run",
                    side_effect=lambda command, *, echo: commands.append(
                        list(command)
                    ),
                ),
            ):
                self.assertEqual(
                    wrapper.main(
                        [
                            "--mac68k-input-resource-source",
                            "One.r",
                            "--mac68k-input-resource-source",
                            "Two.r",
                            "--mac68k-input-resource-fork",
                            "Existing.rsrc",
                            "--mac68k-no-verify",
                            "main.c",
                            "-o",
                            str(root / "Application.bin"),
                        ]
                    ),
                    0,
                )

        self.assertEqual(len(commands), 6)
        self.assertEqual(commands[0][commands[0].index("-c") + 1],
                         str(runtime / "cxxabi.c"))
        self.assertEqual(commands[1][commands[1].index("-c") + 1],
                         str(runtime / "softfloat.c"))
        self.assertEqual(commands[2][commands[2].index("-c") + 1],
                         str(runtime / "softdouble.c"))

        link_command = commands[3]
        self.assertTrue(any(value.endswith("cxxabi.o") for value in link_command))
        self.assertTrue(any(value.endswith("softfloat.o") for value in link_command))
        self.assertTrue(any(value.endswith("softdouble.o") for value in link_command))

        rez_command = commands[4]
        self.assertEqual(rez_command[0], sys.executable)
        self.assertEqual(
            rez_command[1], str(runtime / "mac68k_rez.py")
        )
        self.assertEqual(rez_command[2:5], ["compile", "One.r", "Two.r"])
        self.assertEqual(rez_command[-2], "-o")

        pack_command = commands[5]
        self.assertEqual(
            pack_command[1], str(runtime / "llvm_mac68k_pack.py")
        )
        fork_indices = [
            index
            for index, value in enumerate(pack_command)
            if value == "--input-resource-fork"
        ]
        self.assertEqual(len(fork_indices), 2)
        self.assertEqual(
            pack_command[fork_indices[0] + 1], "Existing.rsrc"
        )
        self.assertTrue(
            pack_command[fork_indices[1] + 1].endswith(
                "source-resources.rsrc"
            )
        )


if __name__ == "__main__":
    unittest.main()
