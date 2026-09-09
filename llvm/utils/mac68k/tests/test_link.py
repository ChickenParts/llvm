#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

from __future__ import annotations

import importlib.util
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

MODULE_PATH = pathlib.Path(__file__).resolve().parents[1] / "mac68k_link.py"
sys.path.insert(0, str(MODULE_PATH.parent))

# The linker frontend imports the packer and verifier at module load time. The
# behavioral tests below mock their boundaries, so tiny placeholders are enough
# when this test is run in isolation.
for module_name in ("llvm_mac68k_pack", "mac68k_verify"):
    if module_name not in sys.modules:
        module = mock.MagicMock()
        module.PackError = ValueError
        if module_name == "llvm_mac68k_pack":
            module._CONTAINER_FORMATS = (
                "macbinary",
                "applesingle",
                "resource-fork",
            )
        sys.modules[module_name] = module

SPEC = importlib.util.spec_from_file_location("mac68k_link", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
link = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(link)


class ArgumentTests(unittest.TestCase):
    def test_split_output_accepts_separate_and_joined_forms(self) -> None:
        output, arguments = link._split_output(
            ["one.o", "-o", "first.bin", "two.o", "-osecond.bin", "three.o"]
        )
        self.assertEqual(output, pathlib.Path("second.bin"))
        self.assertEqual(arguments, ["one.o", "two.o", "three.o"])

    def test_split_output_rejects_missing_value(self) -> None:
        with self.assertRaisesRegex(link.LinkError, "requires an argument"):
            link._split_output(["input.o", "-o"])

    def test_strip_driver_only_preserves_linker_order(self) -> None:
        self.assertEqual(
            link._strip_driver_only(
                ["one.o", "--sysroot=/unused", "-Llibrary", "-lfoo", "two.o"]
            ),
            ["one.o", "-Llibrary", "-lfoo", "two.o"],
        )

    def test_expands_nested_response_files_and_literal_at(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            nested = temporary / "nested.rsp"
            nested.write_text('"two words.o" @@literal-at.o', encoding="utf-8")
            outer = temporary / "outer.rsp"
            outer.write_text(
                f"one.o @{nested.name} -Llibrary", encoding="utf-8"
            )

            expanded = link._expand_response_files(
                [f"@{outer.name}", "tail.o"], cwd=temporary
            )

        self.assertEqual(
            expanded,
            ["one.o", "two words.o", "@literal-at.o", "-Llibrary", "tail.o"],
        )

    def test_rejects_recursive_response_file(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            response = temporary / "recursive.rsp"
            response.write_text(f"@{response.name}", encoding="utf-8")
            with self.assertRaisesRegex(link.LinkError, "recursive response file"):
                link._expand_response_files([f"@{response.name}"], cwd=temporary)

    def test_rejects_malformed_response_file(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            response = temporary / "malformed.rsp"
            response.write_text('"unterminated', encoding="utf-8")
            with self.assertRaisesRegex(link.LinkError, "unterminated|malformed"):
                link._expand_response_files([f"@{response.name}"], cwd=temporary)

    def test_windows_response_tokenizer(self) -> None:
        self.assertEqual(
            link._split_windows_command_line(
                'one.o "two words.o" C:\\objects\\three.o ""'
            ),
            ["one.o", "two words.o", "C:\\objects\\three.o", ""],
        )

    def test_parser_accepts_all_container_formats(self) -> None:
        for container_format in link.pack._CONTAINER_FORMATS:
            with self.subTest(container_format=container_format):
                options, unknown = link._parser().parse_known_args(
                    ["--mac68k-format", container_format]
                )
                self.assertEqual(options.mac68k_format, container_format)
                self.assertEqual(unknown, [])

    def test_hoists_namespaced_options_after_linker_delimiter(self) -> None:
        self.assertEqual(
            link._hoist_frontend_options(
                [
                    "--mac68k-runtime-dir",
                    "/runtime",
                    "--",
                    "one.o",
                    "--mac68k-format",
                    "applesingle",
                    "-Llibrary",
                ]
            ),
            [
                "--mac68k-runtime-dir",
                "/runtime",
                "--mac68k-format",
                "applesingle",
                "--",
                "one.o",
                "-Llibrary",
            ],
        )

    def test_hoist_preserves_unknown_linker_arguments(self) -> None:
        self.assertEqual(
            link._hoist_frontend_options(
                ["--", "--start-group", "one.o", "-lfoo", "--end-group"]
            ),
            ["--", "--start-group", "one.o", "-lfoo", "--end-group"],
        )

    def test_hoist_rejects_missing_frontend_option_value(self) -> None:
        with self.assertRaisesRegex(link.LinkError, "requires an argument"):
            link._hoist_frontend_options(["--", "one.o", "--mac68k-format"])


class CommandTests(unittest.TestCase):
    def test_compile_runtime_uses_68000_abi_defaults(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            runtime = temporary / "runtime"
            runtime.mkdir()
            (runtime / "include").mkdir()
            for source in (
                "crt0.s",
                "runtime.s",
                "cxxabi.c",
                "softfloat.c",
                "softdouble.c",
            ):
                (runtime / source).write_text("\n")

            commands: list[list[str]] = []
            with mock.patch.object(
                link,
                "_run",
                side_effect=lambda command, *, echo: commands.append(list(command)),
            ):
                outputs = link._compile_runtime(
                    clang="clang-test",
                    runtime=runtime,
                    temporary=temporary,
                    echo=True,
                )

        self.assertEqual(
            [path.name for path in outputs],
            [
                "crt0.o",
                "runtime.o",
                "cxxabi.o",
                "softfloat.o",
                "softdouble.o",
            ],
        )
        self.assertEqual(len(commands), 5)
        for command in commands:
            self.assertEqual(command[0], "clang-test")
            self.assertIn("--target=m68k-unknown-elf", command)
            self.assertIn("-mcpu=M68000", command)
            self.assertIn("-ffixed-a4", command)
            self.assertIn("-ffixed-a5", command)
            self.assertIn("-fno-pic", command)
            self.assertIn("-c", command)
        self.assertIn("-std=c11", commands[2])
        self.assertIn("-std=c11", commands[3])
        self.assertIn("-std=c11", commands[4])
        self.assertIn(str(runtime / "softfloat.c"), commands[3])
        self.assertIn(str(runtime / "softdouble.c"), commands[4])

    def test_link_elf_adds_runtime_before_user_inputs(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            runtime = temporary / "runtime"
            runtime.mkdir()
            command: list[str] = []
            with mock.patch.object(
                link, "_run", side_effect=lambda value, *, echo: command.extend(value)
            ):
                link._link_elf(
                    linker="ld.lld-test",
                    runtime=runtime,
                    runtime_objects=[temporary / "crt0.o", temporary / "runtime.o"],
                    user_arguments=["one.o", "--sysroot=/ignored", "two.o"],
                    output=temporary / "image.elf",
                    echo=False,
                )

        self.assertEqual(command[0], "ld.lld-test")
        self.assertIn("--emit-relocs", command)
        self.assertIn("--gc-sections", command)
        self.assertNotIn("--sysroot=/ignored", command)
        self.assertLess(
            command.index(str(temporary / "runtime.o")), command.index("one.o")
        )
        self.assertEqual(command[-2:], ["-o", str(temporary / "image.elf")])


class MainTests(unittest.TestCase):
    def test_final_link_packages_and_verifies(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            runtime = temporary / "runtime"
            runtime.mkdir()
            (runtime / "include").mkdir()
            for name in link._RUNTIME_FILES:
                (runtime / name).write_text("\n")
            output = temporary / "Classic.as"
            raw_fork = temporary / "Classic.rsrc"
            copied_elf = temporary / "Classic.elf"

            def make_elf(**kwargs: object) -> None:
                pathlib.Path(kwargs["output"]).write_bytes(b"ELF")

            with (
                mock.patch.object(
                    link,
                    "_compile_runtime",
                    return_value=[temporary / "crt0.o"],
                ),
                mock.patch.object(
                    link, "_link_elf", side_effect=make_elf
                ) as link_elf,
                mock.patch.object(link, "_package") as package,
                mock.patch.object(
                    link.verify, "verify", return_value="verified"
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
                        "--mac68k-name",
                        "Native",
                        "--mac68k-resource-fork",
                        str(raw_fork),
                        "--mac68k-emit-elf",
                        str(copied_elf),
                        "-o",
                        str(output),
                        "--",
                        "one.o",
                        "--mac68k-format",
                        "applesingle",
                        "-Llibrary",
                        "-lfoo",
                    ]
                )

        self.assertEqual(result, 0)
        link_elf.assert_called_once()
        self.assertEqual(
            link_elf.call_args.kwargs["user_arguments"],
            ["one.o", "-Llibrary", "-lfoo"],
        )
        package.assert_called_once()
        self.assertEqual(package.call_args.kwargs["output"], output.resolve())
        self.assertEqual(package.call_args.kwargs["container_format"], "applesingle")
        self.assertEqual(package.call_args.kwargs["name"], "Native")
        self.assertEqual(package.call_args.kwargs["resource_fork_path"], raw_fork)
        verify.assert_called_once_with(output.resolve())

    def test_relocatable_link_is_passed_straight_to_lld(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            runtime = temporary / "runtime"
            runtime.mkdir()
            (runtime / "include").mkdir()
            for name in link._RUNTIME_FILES:
                (runtime / name).write_text("\n")
            output = temporary / "combined.o"

            with mock.patch.object(link, "_run") as run:
                result = link.main(
                    [
                        "--mac68k-clang",
                        "clang-test",
                        "--mac68k-ld-lld",
                        "ld.lld-test",
                        "--mac68k-runtime-dir",
                        str(runtime),
                        "-r",
                        "one.o",
                        "two.o",
                        "-o",
                        str(output),
                    ]
                )

        self.assertEqual(result, 0)
        run.assert_called_once_with(
            ["ld.lld-test", "-r", "one.o", "two.o", "-o", str(output)],
            echo=False,
        )


if __name__ == "__main__":
    unittest.main()
