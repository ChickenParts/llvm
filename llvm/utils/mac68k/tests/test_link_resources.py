#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import pathlib
import sys
import tempfile
import unittest
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_link as link


class LinkResourceSourceTests(unittest.TestCase):
    def tearDown(self) -> None:
        link._RESOURCE_SOURCES.clear()

    def test_hoists_source_option_after_linker_delimiter(self) -> None:
        self.assertEqual(
            link._hoist_frontend_options(
                [
                    "--",
                    "main.o",
                    "--mac68k-input-resource-source",
                    "Resources.r",
                    "-lhelper",
                ]
            ),
            [
                "--mac68k-input-resource-source",
                "Resources.r",
                "--",
                "main.o",
                "-lhelper",
            ],
        )

    def test_parser_records_repeatable_source_inputs(self) -> None:
        options, unknown = link._parser().parse_known_args(
            [
                "--mac68k-input-resource-source",
                "One.r",
                "--mac68k-input-resource-source=Two.r",
            ]
        )
        self.assertEqual(unknown, [])
        self.assertEqual(
            options.mac68k_input_resource_source,
            [pathlib.Path("One.r"), pathlib.Path("Two.r")],
        )
        self.assertEqual(
            link._RESOURCE_SOURCES,
            [pathlib.Path("One.r"), pathlib.Path("Two.r")],
        )

    def test_package_compiles_and_appends_one_resource_fork(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            source = root / "Resources.r"
            source.write_text(
                "data 'STR ' (128) { \"Hello\" };",
                encoding="utf-8",
            )
            existing = root / "Existing.rsrc"
            existing.write_bytes(b"existing")
            link._RESOURCE_SOURCES[:] = [source]

            def package(**kwargs: object) -> tuple[int, int]:
                inputs = kwargs["input_resource_forks"]
                self.assertEqual(inputs[0], existing)
                self.assertEqual(len(inputs), 2)
                compiled = inputs[1]
                self.assertIsInstance(compiled, pathlib.Path)
                self.assertEqual(compiled.read_bytes(), b"compiled")
                return 2, 3

            with (
                mock.patch(
                    "mac68k_rez.compile_sources",
                    return_value=b"compiled",
                ) as compile_sources,
                mock.patch.object(
                    link, "_BASE_PACKAGE", side_effect=package
                ) as base_package,
            ):
                result = link._package(
                    elf_path=root / "Application.elf",
                    output=root / "Application.bin",
                    container_format="macbinary",
                    name="Application",
                    creator="LLVM",
                    preferred_size=512 * 1024,
                    minimum_size=128 * 1024,
                    size_flags=0,
                    input_resource_forks=(existing,),
                    resource_fork_path=None,
                    segment_manifest=None,
                )

        self.assertEqual(result, (2, 3))
        compile_sources.assert_called_once_with((source,))
        base_package.assert_called_once()

    def test_package_without_sources_is_a_direct_passthrough(self) -> None:
        with mock.patch.object(
            link, "_BASE_PACKAGE", return_value=None
        ) as base_package:
            result = link._package(
                elf_path=pathlib.Path("Application.elf"),
                output=pathlib.Path("Application.bin"),
                container_format="macbinary",
                name="Application",
                creator="LLVM",
                preferred_size=512 * 1024,
                minimum_size=128 * 1024,
                size_flags=0,
                input_resource_forks=(),
                resource_fork_path=None,
                segment_manifest=None,
            )
        self.assertIsNone(result)
        base_package.assert_called_once()

    def test_relocatable_link_rejects_resource_source(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            runtime = root / "runtime"
            runtime.mkdir()
            (runtime / "include").mkdir()
            for name in link._RUNTIME_FILES:
                (runtime / name).write_text("\n", encoding="utf-8")

            with self.assertRaisesRegex(
                link.LinkError, "incompatible with relocatable"
            ):
                link.main(
                    [
                        "--mac68k-clang",
                        "clang-test",
                        "--mac68k-ld-lld",
                        "ld.lld-test",
                        "--mac68k-runtime-dir",
                        str(runtime),
                        "--mac68k-input-resource-source",
                        str(root / "Resources.r"),
                        "-r",
                        "one.o",
                        "-o",
                        str(root / "combined.o"),
                    ]
                )

        self.assertEqual(link._RESOURCE_SOURCES, [])

    def test_main_clears_stale_source_state(self) -> None:
        link._RESOURCE_SOURCES.append(pathlib.Path("stale.r"))
        with mock.patch.object(
            link, "_BASE_MAIN", return_value=0
        ) as base_main:
            self.assertEqual(link.main(["one.o"]), 0)
        base_main.assert_called_once_with(["one.o"])
        self.assertEqual(link._RESOURCE_SOURCES, [])


if __name__ == "__main__":
    unittest.main()
