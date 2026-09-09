#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import importlib.util
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
MODULE_PATH = ROOT / "mac68k_link.py"
SPEC = importlib.util.spec_from_file_location("mac68k_link_resource_test", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
link = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(link)


class ResourceLinkArgumentTests(unittest.TestCase):
    def test_parser_accepts_repeated_resource_inputs(self) -> None:
        options, unknown = link._parser().parse_known_args(
            [
                "--mac68k-input-resource-fork",
                "Menus.rsrc",
                "--mac68k-input-resource-fork=Icons.rsrc",
            ]
        )
        self.assertEqual(
            options.mac68k_input_resource_fork,
            [pathlib.Path("Menus.rsrc"), pathlib.Path("Icons.rsrc")],
        )
        self.assertEqual(unknown, [])

    def test_parser_accepts_macbinary_ii_output(self) -> None:
        options, unknown = link._parser().parse_known_args(
            ["--mac68k-format", "macbinary2"]
        )
        self.assertEqual(options.mac68k_format, "macbinary2")
        self.assertEqual(unknown, [])

    def test_hoists_repeated_resource_inputs_from_wl_arguments(self) -> None:
        self.assertEqual(
            link._hoist_frontend_options(
                [
                    "--",
                    "one.o",
                    "--mac68k-input-resource-fork",
                    "Menus.rsrc",
                    "-Llibrary",
                    "--mac68k-input-resource-fork=Icons.rsrc",
                ]
            ),
            [
                "--mac68k-input-resource-fork",
                "Menus.rsrc",
                "--mac68k-input-resource-fork=Icons.rsrc",
                "--",
                "one.o",
                "-Llibrary",
            ],
        )

    def test_main_forwards_resource_inputs_only_to_packager(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            runtime = temporary / "runtime"
            runtime.mkdir()
            (runtime / "include").mkdir()
            for name in link._RUNTIME_FILES:
                (runtime / name).write_text("\n", encoding="utf-8")
            output = temporary / "Application.bin"
            menu_fork = temporary / "Menus.rsrc"
            icon_fork = temporary / "Icons.rsrc"

            def make_elf(**kwargs: object) -> None:
                pathlib.Path(kwargs["output"]).write_bytes(b"ELF")

            with (
                mock.patch.object(
                    link,
                    "_compile_runtime",
                    return_value=[temporary / "crt0.o"],
                ),
                mock.patch.object(link, "_link_elf", side_effect=make_elf) as link_elf,
                mock.patch.object(link, "_package") as package,
                mock.patch.object(link.verify, "verify", return_value="verified"),
            ):
                result = link.main(
                    [
                        "--mac68k-clang",
                        "clang-test",
                        "--mac68k-ld-lld",
                        "ld.lld-test",
                        "--mac68k-runtime-dir",
                        str(runtime),
                        "-o",
                        str(output),
                        "--",
                        "one.o",
                        "--mac68k-input-resource-fork",
                        str(menu_fork),
                        "--mac68k-input-resource-fork",
                        str(icon_fork),
                    ]
                )

        self.assertEqual(result, 0)
        self.assertEqual(link_elf.call_args.kwargs["user_arguments"], ["one.o"])
        self.assertEqual(
            package.call_args.kwargs["input_resource_forks"],
            [menu_fork, icon_fork],
        )


class RuntimeObjectTests(unittest.TestCase):
    def test_prefers_complete_prebuilt_runtime(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            runtime = temporary / "runtime"
            runtime.mkdir()
            expected = []
            for name in link._PREBUILT_RUNTIME_OBJECTS:
                path = runtime / name
                path.write_bytes(b"object")
                expected.append(path)

            with mock.patch.object(link, "_compile_runtime") as compile_runtime:
                actual = link._runtime_objects(
                    clang="clang-test",
                    runtime=runtime,
                    temporary=temporary,
                    echo=False,
                )

        self.assertEqual(actual, expected)
        compile_runtime.assert_not_called()

    def test_rejects_partial_prebuilt_runtime(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            runtime = temporary / "runtime"
            runtime.mkdir()
            (runtime / link._PREBUILT_RUNTIME_OBJECTS[0]).write_bytes(b"object")

            with self.assertRaisesRegex(link.LinkError, "partial prebuilt"):
                link._runtime_objects(
                    clang="clang-test",
                    runtime=runtime,
                    temporary=temporary,
                    echo=False,
                )

    def test_compiles_source_fallback_when_no_objects_exist(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            runtime = temporary / "runtime"
            runtime.mkdir()
            expected = [temporary / "crt0.o"]

            with mock.patch.object(
                link, "_compile_runtime", return_value=expected
            ) as compile_runtime:
                actual = link._runtime_objects(
                    clang="clang-test",
                    runtime=runtime,
                    temporary=temporary,
                    echo=True,
                )

        self.assertEqual(actual, expected)
        compile_runtime.assert_called_once_with(
            clang="clang-test",
            runtime=runtime,
            temporary=temporary,
            echo=True,
        )


if __name__ == "__main__":
    unittest.main()
