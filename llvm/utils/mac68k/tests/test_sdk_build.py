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

    def test_publish_directory_rolls_back_on_failure(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            output = root / "output"
            output.mkdir()
            (output / "old.txt").write_text("old", encoding="utf-8")

            with self.assertRaises(RuntimeError):
                with sdk_cli._publish_directory(output) as staged:
                    (staged / "new.txt").write_text("new", encoding="utf-8")
                    raise RuntimeError("stop publication")

            self.assertEqual(
                (output / "old.txt").read_text(encoding="utf-8"),
                "old",
            )
            self.assertFalse((output / "new.txt").exists())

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
            staged_import = write_bundle.call_args.args[1]
            self.assertEqual(staged_import.name, "imported")
            generate.assert_called_once()
            generated_input, staged_generated = generate.call_args.args
            self.assertEqual(generated_input, staged_import)
            self.assertEqual(staged_generated.name, "generated")
            self.assertEqual(staged_generated.parent, staged_import.parent)
            manifest = json.loads((output / "build.json").read_text())
            self.assertEqual(manifest["status"], "complete")
            self.assertEqual(manifest["generation"]["bridges"]["generated"], 8)

    def test_build_records_unsupported_generation_without_failing_by_default(self) -> None:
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
                mock.patch.object(sdk_cli, "write_sdk_bundle"),
                mock.patch.object(
                    sdk_cli,
                    "generate_from_path",
                    return_value=generated(unsupported=3),
                ),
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
            manifest = json.loads((output / "build.json").read_text())
            self.assertEqual(manifest["status"], "generated-with-unsupported")
            self.assertEqual(manifest["generation"]["unsupported"], 3)

    def test_build_can_require_every_declaration_to_be_supported(self) -> None:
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
                mock.patch.object(sdk_cli, "write_sdk_bundle"),
                mock.patch.object(
                    sdk_cli,
                    "generate_from_path",
                    return_value=generated(unsupported=1),
                ),
            ):
                status = sdk_cli.main(
                    [
                        "build",
                        "--sdk-root",
                        str(sdk_root),
                        "--fail-on-unsupported",
                        "-o",
                        str(output),
                    ]
                )

            self.assertEqual(status, 1)
            manifest = json.loads((output / "build.json").read_text())
            self.assertEqual(manifest["status"], "generated-with-unsupported")

    def test_build_treats_semantic_conflicts_as_release_failures(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            sdk_root = root / "sdk"
            output = root / "output"
            sdk_root.mkdir()
            stale = output / "generated" / "stale.txt"
            stale.parent.mkdir(parents=True)
            stale.write_text("obsolete", encoding="utf-8")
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
            self.assertFalse((output / "generated").exists())
            manifest = json.loads((output / "build.json").read_text())
            self.assertEqual(manifest["status"], "incomplete-import")
            self.assertEqual(manifest["coverage"]["conflicts"], 2)

    def test_failed_generation_preserves_previous_complete_output(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            sdk_root = root / "sdk"
            output = root / "output"
            sdk_root.mkdir()
            output.mkdir()
            marker = output / "previous.txt"
            marker.write_text("complete", encoding="utf-8")
            with (
                mock.patch.object(
                    sdk_cli,
                    "_import_complete",
                    return_value=imported(document()),
                ),
                mock.patch.object(sdk_cli, "write_sdk_bundle"),
                mock.patch.object(
                    sdk_cli,
                    "generate_from_path",
                    side_effect=RuntimeError("generation failed"),
                ),
            ):
                with self.assertRaises(RuntimeError):
                    sdk_cli.main(
                        [
                            "build",
                            "--sdk-root",
                            str(sdk_root),
                            "-o",
                            str(output),
                        ]
                    )

            self.assertEqual(marker.read_text(encoding="utf-8"), "complete")
            self.assertEqual(
                sorted(path.name for path in output.iterdir()),
                ["previous.txt"],
            )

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
            generate.assert_called_once()
            generated_input, staged_output = generate.call_args.args
            self.assertEqual(generated_input, imported_root)
            self.assertEqual(staged_output.parent, generated_root.parent)
            self.assertTrue(staged_output.name.startswith(".generated.tmp-"))
            self.assertTrue(generated_root.is_dir())

    def test_generate_can_fail_on_unsupported_declarations(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            imported_root = root / "imported"
            generated_root = root / "generated"
            with (
                mock.patch.object(
                    sdk_cli,
                    "load_sdk_document",
                    return_value=document(),
                ),
                mock.patch.object(
                    sdk_cli,
                    "generate_from_path",
                    return_value=generated(unsupported=2),
                ),
            ):
                status = sdk_cli.main(
                    [
                        "generate",
                        str(imported_root),
                        "-o",
                        str(generated_root),
                        "--fail-on-unsupported",
                    ]
                )

            self.assertEqual(status, 1)
            self.assertTrue(generated_root.is_dir())

    def test_matrix_builds_every_requested_profile(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            sdk_root = root / "sdk"
            output = root / "matrix"
            sdk_root.mkdir()
            obsolete = output / "obsolete-profile" / "generated" / "stale.txt"
            obsolete.parent.mkdir(parents=True)
            obsolete.write_text("obsolete", encoding="utf-8")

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
            self.assertFalse((output / "obsolete-profile").exists())
            matrix = json.loads((output / "matrix.json").read_text())
            self.assertEqual(
                [row["profile"] for row in matrix["profiles"]],
                ["system6-m68000", "system7-m68000"],
            )
            markdown = (output / "PROFILE_MATRIX.md").read_text()
            self.assertIn("system6-m68000", markdown)
            self.assertIn("system7-m68000", markdown)

    def test_matrix_can_require_every_profile_to_be_supported(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            sdk_root = root / "sdk"
            output = root / "matrix"
            sdk_root.mkdir()

            def import_profile(args: object) -> SimpleNamespace:
                return imported(document(getattr(args, "profile")))

            def generate_profile(_input: object, _output: object) -> SimpleNamespace:
                unsupported = 1 if "system6" in str(_input) else 0
                return generated(unsupported=unsupported)

            with (
                mock.patch.object(
                    sdk_cli, "_import_complete", side_effect=import_profile
                ),
                mock.patch.object(sdk_cli, "write_sdk_bundle"),
                mock.patch.object(
                    sdk_cli,
                    "generate_from_path",
                    side_effect=generate_profile,
                ),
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
                        "--fail-on-unsupported",
                        "-o",
                        str(output),
                    ]
                )

            self.assertEqual(status, 1)
            system6 = json.loads(
                (output / "system6-m68000" / "build.json").read_text()
            )
            self.assertEqual(system6["status"], "generated-with-unsupported")


if __name__ == "__main__":
    unittest.main()
