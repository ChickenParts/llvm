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
sys.path.insert(0, str(ROOT / "api"))

from mac68k_importer import sdk_cli


def document(
    profile: str = "system7-m68000",
    *,
    failed_headers: int = 0,
    error_diagnostics: int = 0,
    conflicts: int = 0,
) -> dict[str, object]:
    return {
        "profile": {
            "id": profile,
            "target": "m68k-apple-classic",
            "description": "test profile",
            "predefines": {},
        },
        "source": {"aggregate_sha256": "a" * 64},
        "coverage": {
            "requested_headers": 3,
            "imported_headers": 3 - failed_headers,
            "failed_headers": failed_headers,
            "source_files": 3,
            "declarations": {
                "typedefs": 10,
                "records": 8,
                "enums": 4,
                "routines": 12,
                "variables": 2,
                "macros": 6,
            },
            "routine_abi_kinds": {"stack-trap": 8, "external": 4},
            "conflicts": conflicts,
            "error_diagnostics": error_diagnostics,
            "warning_diagnostics": 0,
        },
    }


def imported(value: dict[str, object]) -> SimpleNamespace:
    return SimpleNamespace(document=value)


def generated(*, unsupported: int = 0) -> SimpleNamespace:
    return SimpleNamespace(
        manifest={
            "headers": 3,
            "bridges": {"generated": 8, "declaration-only": 4},
            "unsupported": unsupported,
        }
    )


class WholeSDKCommandTests(unittest.TestCase):
    def test_cli_uses_the_complete_generator(self) -> None:
        self.assertEqual(
            sdk_cli.generate_from_path.__module__,
            "mac68k_importer.sdkgen_complete",
        )

    def test_build_imports_and_generates_in_one_command(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            sdk_root = root / "sdk"
            output = root / "output"
            sdk_root.mkdir()
            with (
                mock.patch.object(
                    sdk_cli,
                    "_import_complete",
                    return_value=imported(document()),
                ),
                mock.patch.object(sdk_cli, "write_sdk_bundle") as write_bundle,
                mock.patch.object(
                    sdk_cli,
                    "generate_from_path",
                    return_value=generated(),
                ) as generate,
            ):
                status = sdk_cli.main(
                    [
                        "build",
                        "--sdk-root",
                        str(sdk_root),
                        "-o",
                        str(output),
                    ]
                )

            self.assertEqual(status, 0)
            write_bundle.assert_called_once()
            self.assertEqual(write_bundle.call_args.args[1], output / "imported")
            generate.assert_called_once_with(
                output / "imported", output / "generated"
            )
            manifest = json.loads((output / "build.json").read_text())
            self.assertEqual(manifest["status"], "complete")
            self.assertEqual(manifest["generation"]["bridges"]["generated"], 8)

    def test_build_treats_semantic_conflicts_as_release_failures(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            sdk_root = root / "sdk"
            output = root / "output"
            sdk_root.mkdir()
            with (
                mock.patch.object(
                    sdk_cli,
                    "_import_complete",
                    return_value=imported(document(conflicts=2)),
                ),
                mock.patch.object(sdk_cli, "write_sdk_bundle"),
                mock.patch.object(sdk_cli, "generate_from_path") as generate,
            ):
                status = sdk_cli.main(
                    [
                        "build",
                        "--sdk-root",
                        str(sdk_root),
                        "-o",
                        str(output),
                    ]
                )

            self.assertEqual(status, 1)
            generate.assert_not_called()
            manifest = json.loads((output / "build.json").read_text())
            self.assertEqual(manifest["status"], "incomplete-import")
            self.assertEqual(manifest["coverage"]["conflicts"], 2)

    def test_generate_rejects_an_incomplete_bundle_by_default(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            with (
                mock.patch.object(
                    sdk_cli,
                    "load_sdk_document",
                    return_value=document(failed_headers=1),
                ),
                mock.patch.object(sdk_cli, "generate_from_path") as generate,
            ):
                with self.assertRaises(SystemExit) as raised:
                    sdk_cli.main(
                        [
                            "generate",
                            str(root / "imported"),
                            "-o",
                            str(root / "generated"),
                        ]
                    )

            self.assertEqual(raised.exception.code, 1)
            generate.assert_not_called()

    def test_generate_can_be_forced_for_auditing(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            imported_root = root / "imported"
            generated_root = root / "generated"
            with (
                mock.patch.object(
                    sdk_cli,
                    "load_sdk_document",
                    return_value=document(error_diagnostics=1),
                ),
                mock.patch.object(
                    sdk_cli,
                    "generate_from_path",
                    return_value=generated(unsupported=1),
                ) as generate,
            ):
                status = sdk_cli.main(
                    [
                        "generate",
                        str(imported_root),
                        "-o",
                        str(generated_root),
                        "--allow-incomplete",
                    ]
                )

            self.assertEqual(status, 0)
            generate.assert_called_once_with(imported_root, generated_root)

    def test_matrix_builds_every_requested_profile(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            sdk_root = root / "sdk"
            output = root / "matrix"
            sdk_root.mkdir()

            def import_profile(args: object) -> SimpleNamespace:
                return imported(document(getattr(args, "profile")))

            with (
                mock.patch.object(
                    sdk_cli, "_import_complete", side_effect=import_profile
                ),
                mock.patch.object(sdk_cli, "write_sdk_bundle") as write_bundle,
                mock.patch.object(
                    sdk_cli,
                    "generate_from_path",
                    side_effect=lambda _input, _output: generated(),
                ) as generate,
            ):
                status = sdk_cli.main(
                    [
                        "matrix",
                        "--sdk-root",
                        str(sdk_root),
                        "--profile",
                        "system6-m68000",
                        "--profile",
                        "system7-m68000",
                        "-o",
                        str(output),
                    ]
                )

            self.assertEqual(status, 0)
            self.assertEqual(write_bundle.call_count, 2)
            self.assertEqual(generate.call_count, 2)
            matrix = json.loads((output / "matrix.json").read_text())
            self.assertEqual(
                [row["profile"] for row in matrix["profiles"]],
                ["system6-m68000", "system7-m68000"],
            )
            markdown = (output / "PROFILE_MATRIX.md").read_text()
            self.assertIn("system6-m68000", markdown)
            self.assertIn("system7-m68000", markdown)


if __name__ == "__main__":
    unittest.main()
