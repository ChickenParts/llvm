#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import json
import pathlib
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_link as link


class SegmentFrontendTests(unittest.TestCase):
    def test_hoists_manifest_option_after_linker_delimiter(self) -> None:
        self.assertEqual(
            link._hoist_frontend_options(
                [
                    "--",
                    "main.o",
                    "--mac68k-segment-manifest",
                    "segments.json",
                    "-lhelper",
                ]
            ),
            [
                "--mac68k-segment-manifest",
                "segments.json",
                "--",
                "main.o",
                "-lhelper",
            ],
        )

    def test_compile_segment_stubs_uses_classic_defaults(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            directory = pathlib.Path(directory_name)
            manifest_path = directory / "segments.json"
            manifest_path.write_text(
                json.dumps(
                    {
                        "version": 1,
                        "resident_exports": ["ResidentBump"],
                        "segments": [
                            {
                                "id": 2,
                                "elf": "segment2.elf",
                                "exports": ["SegmentedAdd"],
                            }
                        ],
                    }
                ),
                encoding="utf-8",
            )
            manifest = link._load_segment_manifest(manifest_path)
            commands: list[list[str]] = []
            with mock.patch.object(
                link,
                "_run",
                side_effect=lambda command, *, echo: commands.append(
                    list(command)
                ),
            ):
                output = link._compile_segment_stubs(
                    clang="clang-test",
                    manifest=manifest,
                    temporary=directory,
                    echo=True,
                )

            assembly = (
                directory / "mac68k-segment-stubs.s"
            ).read_text(encoding="utf-8")
            self.assertEqual(
                output, directory / "mac68k-segment-stubs.o"
            )
            self.assertIn("jmp     (50,%a5)", assembly)
            self.assertNotIn(".globl ResidentBump", assembly)
            self.assertEqual(len(commands), 1)
            self.assertEqual(commands[0][0], "clang-test")
            self.assertIn("--target=m68k-unknown-elf", commands[0])
            self.assertIn("-mcpu=M68000", commands[0])
            self.assertIn("-ffixed-a4", commands[0])
            self.assertIn("-ffixed-a5", commands[0])
            self.assertEqual(
                commands[0][-2:], ["-o", str(output)]
            )

    def test_final_link_keeps_resident_exports_and_repackages(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            directory = pathlib.Path(directory_name)
            runtime = directory / "runtime"
            runtime.mkdir()
            manifest_path = directory / "segments.json"
            manifest_path.write_text("{}", encoding="utf-8")
            output = directory / "Application.bin"
            resident_elf = directory / "Application.elf"
            resident_export = SimpleNamespace(symbol="ResidentBump")
            manifest = SimpleNamespace(
                resident_exports=(resident_export,)
            )
            stubs = directory / "segment-stubs.o"

            def make_elf(**kwargs: object) -> None:
                pathlib.Path(kwargs["output"]).write_bytes(b"ELF")

            with (
                mock.patch.object(
                    link,
                    "_load_segment_manifest",
                    return_value=manifest,
                ),
                mock.patch.object(
                    link,
                    "_runtime_objects",
                    return_value=[directory / "crt0.o"],
                ),
                mock.patch.object(
                    link,
                    "_compile_segment_stubs",
                    return_value=stubs,
                ) as compile_stubs,
                mock.patch.object(
                    link, "_link_elf", side_effect=make_elf
                ) as link_elf,
                mock.patch.object(link, "_package") as package,
                mock.patch(
                    "mac68k_verify_dispatch.verify",
                    return_value="segmented",
                ) as verify,
            ):
                result = link.main(
                    [
                        "--mac68k-clang",
                        "clang-test",
                        "--mac68k-ld-lld",
                        "ld.lld-test",
                        "--mac68k-runtime-dir",
                        str(runtime),
                        "--mac68k-emit-elf",
                        str(resident_elf),
                        "-o",
                        str(output),
                        "--",
                        "main.o",
                        "--mac68k-segment-manifest",
                        str(manifest_path),
                        "-lhelper",
                    ]
                )
                self.assertTrue(resident_elf.is_file())

        self.assertEqual(result, 0)
        compile_stubs.assert_called_once()
        self.assertIs(
            compile_stubs.call_args.kwargs["manifest"], manifest
        )
        self.assertEqual(
            link_elf.call_args.kwargs["user_arguments"],
            [
                "--undefined",
                "ResidentBump",
                "main.o",
                "-lhelper",
                str(stubs),
            ],
        )
        package.assert_called_once()
        self.assertIs(
            package.call_args.kwargs["segment_manifest"], manifest
        )
        verify.assert_called_once_with(output.resolve())

    def test_relocatable_link_rejects_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            directory = pathlib.Path(directory_name)
            runtime = directory / "runtime"
            runtime.mkdir()
            with (
                mock.patch.object(
                    link,
                    "_load_segment_manifest",
                    return_value=object(),
                ),
                mock.patch.object(link, "_run") as run,
            ):
                with self.assertRaisesRegex(
                    link.LinkError, "incompatible"
                ):
                    link.main(
                        [
                            "--mac68k-clang",
                            "clang-test",
                            "--mac68k-ld-lld",
                            "ld.lld-test",
                            "--mac68k-runtime-dir",
                            str(runtime),
                            "--mac68k-segment-manifest",
                            str(directory / "segments.json"),
                            "-r",
                            "one.o",
                        ]
                    )
                run.assert_not_called()


if __name__ == "__main__":
    unittest.main()
