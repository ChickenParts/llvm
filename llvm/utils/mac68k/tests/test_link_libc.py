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
import os
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

MODULE_PATH = pathlib.Path(__file__).resolve().parents[1] / "mac68k_link.py"
sys.path.insert(0, str(MODULE_PATH.parent))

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

SPEC = importlib.util.spec_from_file_location("mac68k_link_libc", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
link = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(link)


class DefaultLibcTests(unittest.TestCase):
    def setUp(self) -> None:
        link._reset_overlay_state()

    def tearDown(self) -> None:
        link._reset_overlay_state()

    def test_namespaced_options_are_hoisted_from_linker_arguments(self) -> None:
        self.assertEqual(
            link._hoist_frontend_options(
                [
                    "--mac68k-name",
                    "Demo",
                    "--",
                    "one.o",
                    "--mac68k-libc",
                    "custom.a",
                    "--mac68k-no-default-libc",
                    "two.o",
                ]
            ),
            [
                "--mac68k-name",
                "Demo",
                "--mac68k-libc",
                "custom.a",
                "--mac68k-no-default-libc",
                "--",
                "one.o",
                "two.o",
            ],
        )

    def test_runtime_relative_archive_is_discovered(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            runtime = pathlib.Path(temporary_name)
            archive = runtime / "lib" / "libc.a"
            archive.parent.mkdir()
            archive.write_bytes(b"!<arch>\n")

            self.assertEqual(link._find_libc_archive(runtime), archive)

    def test_environment_archive_is_validated_and_selected(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            archive = temporary / "custom-libc.a"
            archive.write_bytes(b"!<arch>\n")
            with mock.patch.dict(
                os.environ, {"MAC68K_LIBC": str(archive)}, clear=False
            ):
                link._parser()

            self.assertEqual(link._LIBC_ARCHIVE, archive.resolve())
            self.assertEqual(link._LIBC_ARCHIVE_SOURCE, "environment")

    def test_missing_explicit_archive_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            missing = pathlib.Path(temporary_name) / "missing.a"
            with self.assertRaisesRegex(
                link.LinkError, "archive does not exist"
            ):
                link._validate_libc_archive(missing)

    def test_default_archive_follows_user_inputs(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            runtime = temporary / "runtime"
            archive = runtime / "lib" / "libc.a"
            archive.parent.mkdir(parents=True)
            archive.write_bytes(b"!<arch>\n")
            output = temporary / "application.elf"
            commands: list[list[str]] = []

            with mock.patch.object(
                link,
                "_BASE_RUN",
                side_effect=lambda command, *, echo: commands.append(
                    list(command)
                ),
            ):
                link._link_elf(
                    linker="ld.lld",
                    runtime=runtime,
                    runtime_objects=[temporary / "crt0.o"],
                    user_arguments=["main.o", "-luser"],
                    output=output,
                    echo=False,
                )

            self.assertEqual(len(commands), 1)
            command = commands[0]
            self.assertLess(command.index("main.o"), command.index(str(archive)))
            self.assertLess(command.index("-luser"), command.index(str(archive)))
            self.assertLess(command.index(str(archive)), command.index("-o"))

    def test_no_default_libc_suppresses_discovery(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            runtime = temporary / "runtime"
            archive = runtime / "lib" / "libc.a"
            archive.parent.mkdir(parents=True)
            archive.write_bytes(b"!<arch>\n")
            commands: list[list[str]] = []
            link._NO_DEFAULT_LIBC = True

            with mock.patch.object(
                link,
                "_BASE_RUN",
                side_effect=lambda command, *, echo: commands.append(
                    list(command)
                ),
            ):
                link._link_elf(
                    linker="ld.lld",
                    runtime=runtime,
                    runtime_objects=[],
                    user_arguments=["main.o", str(temporary / "explicit.a")],
                    output=temporary / "application.elf",
                    echo=False,
                )

            command = commands[0]
            self.assertNotIn(str(archive), command)
            self.assertIn(str(temporary / "explicit.a"), command)

    def test_explicit_default_and_suppression_conflict(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = pathlib.Path(temporary_name)
            archive = temporary / "libc.a"
            archive.write_bytes(b"!<arch>\n")
            link._LIBC_ARCHIVE = archive
            link._LIBC_ARCHIVE_SOURCE = "option"
            link._NO_DEFAULT_LIBC = True

            with self.assertRaisesRegex(
                link.LinkError, "cannot be combined"
            ):
                link._find_libc_archive(temporary)

    def test_explicit_libc_is_final_link_only(self) -> None:
        link._LIBC_ARCHIVE_SOURCE = "option"
        with self.assertRaisesRegex(link.LinkError, "final-link option"):
            link._run(["ld.lld", "-r", "one.o"], echo=False)


if __name__ == "__main__":
    unittest.main()
