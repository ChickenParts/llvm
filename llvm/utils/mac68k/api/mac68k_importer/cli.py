#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Import historical Macintosh C headers into normalized API/ABI records."""

from __future__ import annotations

import argparse
import json
import pathlib
import shlex
import subprocess
import sys
import tempfile
from collections.abc import Sequence
from typing import Any

from .ast import annotation_map, extract_declarations, parse_record_layouts
from .common import (
    IMPORT_FORMAT,
    IMPORT_VERSION,
    Diagnostic,
    ImportFailure,
    ImportProfile,
    compare_documents,
    sha256_file,
    stable_json,
    validate_import_document,
)
from .source import (
    compatibility_prelude,
    imported_source_files,
    parse_register_pragmas,
    predefine_arguments,
)


def run_command(command: Sequence[str], *, input_text: str | None = None) -> str:
    try:
        completed = subprocess.run(
            command,
            input=input_text,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
    except OSError as error:
        raise ImportFailure(f"cannot execute {command[0]}: {error}") from error
    if completed.returncode != 0:
        rendered = " ".join(shlex.quote(item) for item in command)
        detail = completed.stderr.strip() or completed.stdout.strip()
        raise ImportFailure(f"command failed ({completed.returncode}): {rendered}\n{detail}")
    return completed.stdout


def clang_version(clang: str) -> str:
    output = run_command([clang, "--version"])
    return output.splitlines()[0] if output else clang


def _common_clang_arguments(
    args: argparse.Namespace,
    profile: ImportProfile,
    prelude: pathlib.Path,
) -> list[str]:
    command = [
        args.clang,
        f"--target={profile.target}",
        "-x",
        "c",
        "-std=c11",
        "-fsyntax-only",
        "-Wno-unknown-pragmas",
        "-Wno-ignored-attributes",
        "-Wno-macro-redefined",
        "-include",
        str(prelude),
    ]
    command += predefine_arguments(profile, args.define)
    command += [f"-I{path}" for path in args.include]
    command += ["-I", str(args.sdk_root)]
    return command


def import_header(args: argparse.Namespace) -> dict[str, Any]:
    sdk_root = args.sdk_root.resolve()
    header = args.header.resolve()
    try:
        relative_header = header.relative_to(sdk_root)
    except ValueError as error:
        raise ImportFailure(f"header {header} is outside SDK root {sdk_root}") from error
    if not header.is_file():
        raise ImportFailure(f"header does not exist: {header}")

    profile = ImportProfile.load(args.profiles, args.profile, args.target)
    with tempfile.TemporaryDirectory(prefix="llvm-mac68k-import-") as directory:
        temporary = pathlib.Path(directory)
        prelude = temporary / "mac68k_import_prelude.h"
        prelude.write_text(compatibility_prelude(), encoding="utf-8", newline="\n")
        common = _common_clang_arguments(args, profile, prelude)

        preprocess_command = [*common]
        preprocess_command.remove("-fsyntax-only")
        preprocess_command += ["-E", "-CC", str(header)]
        preprocessed = run_command(preprocess_command)
        registers, source_diagnostics = parse_register_pragmas(preprocessed)

        ast_json = run_command(
            [*common, "-Xclang", "-ast-dump=json", str(header)]
        )
        ast_text = run_command(
            [*common, "-Xclang", "-ast-dump", str(header)]
        )
        layout_command = [
            *common,
            "-Xclang",
            "-fdump-record-layouts-complete",
            str(header),
        ]
        layouts = parse_record_layouts(run_command(layout_command))
        try:
            ast = json.loads(ast_json)
        except json.JSONDecodeError as error:
            raise ImportFailure(
                f"Clang produced invalid AST JSON at {error.lineno}:{error.colno}: "
                f"{error.msg}"
            ) from error
        if not isinstance(ast, dict):
            raise ImportFailure("Clang AST JSON root is not an object")

    sources = imported_source_files(preprocessed, sdk_root)
    absolute_sources = {
        str((sdk_root / item["path"]).resolve())
        for item in sources
    }
    absolute_sources.add(str(header))
    declarations, ast_diagnostics = extract_declarations(
        ast,
        annotation_map(ast_text),
        registers,
        layouts,
        absolute_sources,
    )
    for category in declarations.values():
        for declaration in category:
            source = declaration.get("source")
            if not isinstance(source, dict) or not isinstance(source.get("file"), str):
                continue
            try:
                source["file"] = pathlib.Path(source["file"]).resolve().relative_to(sdk_root).as_posix()
            except (OSError, ValueError):
                # A declaration outside the requested SDK root should already
                # have been filtered. Preserve the spelling for diagnostics if
                # a compiler reports an unusual virtual source path.
                pass
    diagnostics = [*source_diagnostics, *ast_diagnostics]
    normalized_diagnostics: list[Diagnostic] = []
    for diagnostic in diagnostics:
        source = diagnostic.source
        if source is not None:
            try:
                source = pathlib.Path(source).resolve().relative_to(sdk_root).as_posix()
            except (OSError, ValueError):
                pass
        normalized_diagnostics.append(
            Diagnostic(
                diagnostic.severity,
                diagnostic.code,
                diagnostic.message,
                source,
                diagnostic.line,
            )
        )
    diagnostics = normalized_diagnostics
    document: dict[str, Any] = {
        "format": IMPORT_FORMAT,
        "schema_version": IMPORT_VERSION,
        "profile": profile.as_json(),
        "source": {
            "sdk_root_hint": sdk_root.name,
            "requested_header": relative_header.as_posix(),
            "requested_header_sha256": sha256_file(header),
            "files": sources,
        },
        "tool": {
            "name": "llvm-mac68k-import",
            "clang": clang_version(args.clang),
        },
        "declarations": declarations,
        "diagnostics": [item.as_json() for item in diagnostics],
    }
    validate_import_document(document)
    errors = [item for item in diagnostics if item.severity == "error"]
    if errors and not args.allow_errors:
        joined = "; ".join(item.message for item in errors)
        raise ImportFailure(f"import produced {len(errors)} error diagnostic(s): {joined}")
    return document


def load_document(path: pathlib.Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except OSError as error:
        raise ImportFailure(f"cannot read {path}: {error}") from error
    except json.JSONDecodeError as error:
        raise ImportFailure(f"{path}:{error.lineno}:{error.colno}: {error.msg}") from error
    if not isinstance(value, dict):
        raise ImportFailure(f"{path}: document root must be an object")
    validate_import_document(value)
    return value


def write_result(text: str, output: pathlib.Path | None) -> None:
    if output is None:
        sys.stdout.write(text)
        return
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(text, encoding="utf-8", newline="\n")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="llvm-mac68k-import",
        description=(
            "Extract normalized classic Macintosh API/ABI facts from "
            "user-supplied historical C headers using Clang."
        ),
    )
    subcommands = parser.add_subparsers(dest="command", required=True)

    importer = subcommands.add_parser("import", help="import one header")
    importer.add_argument("header", type=pathlib.Path)
    importer.add_argument("-o", "--output", type=pathlib.Path)
    importer.add_argument("--clang", default="clang")
    importer.add_argument("--sdk-root", type=pathlib.Path, required=True)
    importer.add_argument("--profile", default="system7-m68000")
    importer.add_argument(
        "--profiles",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parents[1] / "import-profiles.json",
    )
    importer.add_argument("--target", help="override the profile target triple")
    importer.add_argument("-D", "--define", action="append", default=[])
    importer.add_argument("-I", "--include", action="append", type=pathlib.Path, default=[])
    importer.add_argument("--allow-errors", action="store_true")

    validator = subcommands.add_parser("validate", help="validate an import document")
    validator.add_argument("input", type=pathlib.Path)

    comparer = subcommands.add_parser("compare", help="compare two normalized imports")
    comparer.add_argument("left", type=pathlib.Path)
    comparer.add_argument("right", type=pathlib.Path)
    comparer.add_argument("-o", "--output", type=pathlib.Path)

    prelude = subcommands.add_parser("print-prelude", help="print the parser macro prelude")
    prelude.add_argument("-o", "--output", type=pathlib.Path)
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "import":
            write_result(stable_json(import_header(args)), args.output)
        elif args.command == "validate":
            document = load_document(args.input)
            declarations = document["declarations"]
            print(
                f"{args.input}: "
                f"{len(declarations['typedefs'])} typedefs, "
                f"{len(declarations['records'])} records, "
                f"{len(declarations['enums'])} enums, "
                f"{len(declarations['routines'])} routines"
            )
        elif args.command == "compare":
            write_result(
                stable_json(compare_documents(load_document(args.left), load_document(args.right))),
                args.output,
            )
        elif args.command == "print-prelude":
            write_result(compatibility_prelude(), args.output)
    except ImportFailure as error:
        parser.exit(1, f"llvm-mac68k-import: error: {error}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
