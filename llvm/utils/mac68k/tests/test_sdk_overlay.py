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

LINK_PATH = ROOT / "mac68k_link.py"
LINK_SPEC = importlib.util.spec_from_file_location(
    "mac68k_link_sdk_test", LINK_PATH
)
assert LINK_SPEC is not None and LINK_SPEC.loader is not None
link = importlib.util.module_from_spec(LINK_SPEC)
LINK_SPEC.loader.exec_module(link)

WRAPPER_PATH = ROOT / "mac68k-clang"
WRAPPER_LOADER = SourceFileLoader(
    "mac68k_clang_sdk_test", str(WRAPPER_PATH)
)
WRAPPER_SPEC = importlib.util.spec_from_loader(
    WRAPPER_LOADER.name, WRAPPER_LOADER
)
assert WRAPPER_SPEC is not None
wrapper = importlib.util.module_from_spec(WRAPPER_SPEC)
WRAPPER_LOADER.exec_module(wrapper)


def make_sdk(root: pathlib.Path) -> pathlib.Path:
    sdk = root / "sdk"
    (sdk / "include").mkdir(parents=True)
    (sdk / "runtime").mkdir()
    (sdk / "include" / "MacToolbox.h").write_text(
        "\n", encoding="utf-8"
    )
    (sdk / "runtime" / "toolbox_stubs.s").write_text(
        "\n", encoding="utf-8"
    )
    (sdk / "generation.json").write_text(
        '{"format":"llvm-mac68k-sdk-generation","version":1}\n',
        encoding="utf-8",
    )
    return sdk


def make_runtime(root: pathlib.Path) -> pathlib.Path:
    runtime = root / "runtime"
    runtime.mkdir()
    (runtime / "include").mkdir()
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
        (runtime / "include" / name).write_text(
            "\n", encoding="utf-8"
        )
    return runtime


class LinkOverlayTests(unittest.TestCase):
    def tearDown(self) -> None:
        link._SDK_ROOT = None
        link._RESOURCE_SOURCES.clear()

    def test_sdk_root_validation(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            sdk = make_sdk(root)
            self.assertEqual(
                link._validate_sdk_root(sdk), sdk.resolve()
            )
            (sdk / "runtime" / "toolbox_stubs.s").unlink()
            with self.assertRaisesRegex(
                link.LinkError, "toolbox_stubs.s"
            ):
                link._validate_sdk_root(sdk)

    def test_rejects_unsupported_generation_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            sdk = make_sdk(root)
            (sdk / "generation.json").write_text(
                '{"format":"llvm-mac68k-sdk-generation","version":99}\n',
                encoding="utf-8",
            )
            with self.assertRaisesRegex(
                link.LinkError, "unsupported"
            ):
                link._validate_sdk_root(sdk)
            with self.assertRaisesRegex(
                wrapper.DriverError, "unsupported"
            ):
                wrapper._sdk_root(sdk)

    def test_runtime_objects_compile_generated_toolbox_stubs(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            sdk = make_sdk(root)
            temporary = root / "temporary"
            temporary.mkdir()
            commands: list[list[str]] = []
            link._SDK_ROOT = sdk
            with (
                mock.patch.object(
                    link,
                    "_BASE_RUNTIME_OBJECTS",
                    return_value=[temporary / "crt0.o"],
                ),
                mock.patch.object(
                    link,
                    "_run",
                    side_effect=lambda command, *, echo: commands.append(
                        list(command)
                    ),
                ),
            ):
                outputs = link._runtime_objects(
                    clang="clang-test",
                    runtime=root / "runtime",
                    temporary=temporary,
                    echo=True,
                )

        self.assertEqual(
            outputs,
            [
                temporary / "crt0.o",
                temporary / "mac68k-sdk-toolbox.o",
            ],
        )
        self.assertEqual(len(commands), 1)
        self.assertIn(
            str(sdk / "runtime" / "toolbox_stubs.s"),
            commands[0],
        )
        self.assertNotIn("-std=c11", commands[0])

    def test_relocatable_link_rejects_sdk_overlay(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            sdk = make_sdk(pathlib.Path(directory_name))
            link._SDK_ROOT = sdk
            with self.assertRaisesRegex(
                link.LinkError, "final-link option"
            ):
                link._run(
                    ["ld.lld", "-r", "one.o"], echo=False
                )


class WrapperOverlayTests(unittest.TestCase):
    def test_compile_only_uses_generated_headers_first(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            runtime = make_runtime(root)
            sdk = make_sdk(root)
            commands: list[list[str]] = []
            with (
                mock.patch.dict(
                    wrapper.os.environ,
                    {"MAC68K_RUNTIME_DIR": str(runtime)},
                    clear=False,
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
                result = wrapper.main(
                    [
                        "--mac68k-sdk-root",
                        str(sdk),
                        "-c",
                        "main.c",
                        "-o",
                        "main.o",
                    ]
                )

        self.assertEqual(result, 0)
        self.assertEqual(len(commands), 1)
        command = commands[0]
        sdk_index = command.index(str(sdk / "include"))
        runtime_index = command.index(
            str(runtime / "include")
        )
        self.assertLess(sdk_index, runtime_index)

    def test_final_link_compiles_and_links_generated_stubs(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            runtime = make_runtime(root)
            sdk = make_sdk(root)
            commands: list[list[str]] = []
            with (
                mock.patch.dict(
                    wrapper.os.environ,
                    {"MAC68K_RUNTIME_DIR": str(runtime)},
                    clear=False,
                ),
                mock.patch.object(
                    wrapper, "_tool", side_effect=lambda name, root: name + "-test"
                ),
                mock.patch.object(
                    wrapper,
                    "_run",
                    side_effect=lambda command, *, echo: commands.append(
                        list(command)
                    ),
                ),
            ):
                result = wrapper.main(
                    [
                        "--mac68k-sdk-root",
                        str(sdk),
                        "--mac68k-no-verify",
                        "main.c",
                        "-o",
                        str(root / "Application.bin"),
                    ]
                )

        self.assertEqual(result, 0)
        stub_commands = [
            command
            for command in commands
            if str(
                sdk / "runtime" / "toolbox_stubs.s"
            ) in command
        ]
        self.assertEqual(len(stub_commands), 1)
        self.assertNotIn("-std=c11", stub_commands[0])
        link_commands = [
            command
            for command in commands
            if command[0] == "ld.lld-test"
        ]
        self.assertEqual(len(link_commands), 1)
        self.assertTrue(
            any(
                value.endswith("mac68k-sdk-toolbox.o")
                for value in link_commands[0]
            )
        )

    def test_environment_selects_sdk(self) -> None:
        with tempfile.TemporaryDirectory() as directory_name:
            root = pathlib.Path(directory_name)
            sdk = make_sdk(root)
            with mock.patch.dict(
                wrapper.os.environ,
                {"MAC68K_SDK_ROOT": str(sdk)},
                clear=False,
            ):
                self.assertEqual(
                    wrapper._sdk_root(None), sdk.resolve()
                )


if __name__ == "__main__":
    unittest.main()
