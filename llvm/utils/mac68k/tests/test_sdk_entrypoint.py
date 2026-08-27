#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import argparse
import contextlib
import importlib.util
import io
import pathlib
import sys
import types
import unittest
from unittest import mock

MODULE_PATH = pathlib.Path(__file__).resolve().parents[1] / "mac68k_sdk.py"
SPEC = importlib.util.spec_from_file_location(
    "mac68k_sdk_entrypoint", MODULE_PATH
)
assert SPEC is not None and SPEC.loader is not None
entrypoint = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(entrypoint)


class SDKEntrypointTests(unittest.TestCase):
    def _modules(self):
        package = types.ModuleType("mac68k_importer")
        package.__path__ = []
        sdk_cli = types.ModuleType("mac68k_importer.sdk_cli")
        parser = argparse.ArgumentParser(prog="llvm-mac68k-sdk")
        parser.add_subparsers(dest="command").add_parser("build")
        sdk_cli.build_parser = mock.Mock(return_value=parser)
        sdk_cli.main = mock.Mock(return_value=17)
        package.sdk_cli = sdk_cli

        ledger = types.ModuleType("mac68k_importer.sdkgen_ledger")
        ledger.generate_from_path = object()
        gap = types.ModuleType("mac68k_importer.sdk_gap")
        gap.main = mock.Mock(return_value=23)
        return {
            "mac68k_importer": package,
            "mac68k_importer.sdk_cli": sdk_cli,
            "mac68k_importer.sdkgen_ledger": ledger,
            "mac68k_importer.sdk_gap": gap,
        }

    def test_diff_is_dispatched_without_entering_import_cli(self) -> None:
        modules = self._modules()
        with mock.patch.dict(sys.modules, modules):
            result = entrypoint.main(["diff", "baseline", "current"])
        self.assertEqual(result, 23)
        modules["mac68k_importer.sdk_gap"].main.assert_called_once_with(
            ["baseline", "current"]
        )
        modules["mac68k_importer.sdk_cli"].main.assert_not_called()

    def test_top_level_help_mentions_diff(self) -> None:
        modules = self._modules()
        output = io.StringIO()
        with (
            mock.patch.dict(sys.modules, modules),
            contextlib.redirect_stdout(output),
        ):
            result = entrypoint.main(["--help"])
        self.assertEqual(result, 0)
        self.assertIn("diff BASELINE CURRENT", output.getvalue())
        modules["mac68k_importer.sdk_cli"].main.assert_not_called()

    def test_existing_commands_still_use_the_mature_cli(self) -> None:
        modules = self._modules()
        with mock.patch.dict(sys.modules, modules):
            result = entrypoint.main(["build", "--help"])
        self.assertEqual(result, 17)
        modules["mac68k_importer.sdk_cli"].main.assert_called_once_with(
            ["build", "--help"]
        )
        self.assertIs(
            modules["mac68k_importer.sdk_cli"].generate_from_path,
            modules["mac68k_importer.sdkgen_ledger"].generate_from_path,
        )


if __name__ == "__main__":
    unittest.main()
