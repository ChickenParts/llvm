#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Import, generate, and audit an entire classic Macintosh SDK."""

from __future__ import annotations

import argparse
import contextlib
import copy
import os
import pathlib
import shutil
import sys
import tempfile
from collections.abc import Iterator, Mapping, Sequence
from typing import Any

from .cli import import_header
from .common import ImportFailure, stable_json
from .sdk import (
    import_sdk,
    load_scope,
    load_sdk_document,
    render_coverage,
    write_sdk_bundle,
)
from .sdk_enrich import enrich_document
from .sdkgen_complete import generate_from_path


def _add_import_options(
    parser: argparse.ArgumentParser, *, repeat_profiles: bool = False
) -> None:
    parser.add_argument("--clang", default="clang")
    parser.add_argument("--sdk-root", type=pathlib.Path, required=True)
    if repeat_profiles:
        parser.add_argument(
            "--profile",
            dest="profile_ids",
            action="append",
            default=[],
            help=(
                "profile to import; repeat this option, or omit it to use the "
                "primary and comparison profiles from sdk-scope.json"
            ),
        )
    else:
        parser.add_argument("--profile", default="system7-m68000")
    parser.add_argument(
        "--profiles",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parents[1]
        / "import-profiles.json",
    )
    parser.add_argument("--target", help="override the profile target triple")
    parser.add_argument("-D", "--define", action="append", default=[])
    parser.add_argument(
        "-I", "--include", action="append", type=pathlib.Path, default=[]
    )
    parser.add_argument(
        "--scope",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parents[1] / "sdk-scope.json",
    )
    parser.add_argument("--header-root", action="append", default=[])
    parser.add_argument("--include-glob", action="append", default=[])
    parser.add_argument("--exclude-glob", action="append", default=[])
    parser.add_argument(
        "-j",
        "--jobs",
        type=int,
        default=min(8, max(1, os.cpu_count() or 1)),
    )
    parser.add_argument(
        "--allow-errors",
        action="store_true",
        help=(
            "write outputs and return success despite failed headers, error "
            "diagnostics, or semantic conflicts"
        ),
    )


def _add_generation_strictness(parser: argparse.ArgumentParser) -> None:
    parser.add_argument(
        "--fail-on-unsupported",
        action="store_true",
        help=(
            "return failure when generation retains any declaration in "
            "UNSUPPORTED.md"
        ),
    )


def _import_complete(args: argparse.Namespace):
    def import_complete_header(local_args: argparse.Namespace):
        return enrich_document(local_args, import_header(local_args))

    return import_sdk(args, import_complete_header)


def _coverage_problems(document: Mapping[str, Any]) -> list[str]:
    coverage = document["coverage"]
    problems: list[str] = []
    for key, label in (
        ("failed_headers", "failed headers"),
        ("error_diagnostics", "error diagnostics"),
        ("conflicts", "semantic conflicts"),
    ):
        count = int(coverage.get(key, 0))
        if count:
            problems.append(f"{count} {label}")
    return problems


def _generation_problems(generation: Mapping[str, Any] | None) -> list[str]:
    if generation is None:
        return []
    unsupported = int(generation.get("unsupported", 0))
    return [f"{unsupported} unsupported declarations"] if unsupported else []


def _build_status(
    import_problems: Sequence[str], generation: Mapping[str, Any] | None
) -> str:
    if generation is None:
        return "incomplete-import"
    if import_problems:
        return "generated-with-errors"
    if _generation_problems(generation):
        return "generated-with-unsupported"
    return "complete"


def _summary(document: Mapping[str, Any]) -> str:
    coverage = document["coverage"]
    declarations = coverage["declarations"]
    return (
        f"{coverage['imported_headers']}/{coverage['requested_headers']} headers, "
        f"{declarations['typedefs']} typedefs, "
        f"{declarations['records']} records, "
        f"{declarations['enums']} enums, "
        f"{declarations['routines']} routines, "
        f"{declarations['variables']} variables, "
        f"{declarations['macros']} macros, "
        f"{coverage['conflicts']} conflicts"
    )


def _absolute(path: pathlib.Path) -> pathlib.Path:
    return pathlib.Path(os.path.abspath(path))


@contextlib.contextmanager
def _publish_directory(output: pathlib.Path) -> Iterator[pathlib.Path]:
    """Build a complete directory beside its destination, then publish it."""

    output = _absolute(output)
    if output == output.parent:
        raise ImportFailure(f"refusing to replace filesystem root {output}")
    if output.exists() and (output.is_symlink() or not output.is_dir()):
        raise ImportFailure(f"output path is not a replaceable directory: {output}")
    output.parent.mkdir(parents=True, exist_ok=True)
    stage = pathlib.Path(
        tempfile.mkdtemp(prefix=f".{output.name}.tmp-", dir=output.parent)
    )
    previous = stage.with_name(stage.name + ".previous")
    try:
        yield stage
        if output.exists():
            os.replace(output, previous)
        try:
            os.replace(stage, output)
        except OSError:
            if previous.exists() and not output.exists():
                os.replace(previous, output)
            raise
        if previous.exists():
            shutil.rmtree(previous, ignore_errors=True)
    except BaseException:
        if stage.exists():
            shutil.rmtree(stage, ignore_errors=True)
        if previous.exists() and not output.exists():
            os.replace(previous, output)
        raise


def _write_build_manifest(
    output: pathlib.Path,
    *,
    document: Mapping[str, Any],
    generation: Mapping[str, Any] | None,
    status: str,
) -> None:
    value = {
        "format": "llvm-mac68k-sdk-build",
        "version": 1,
        "status": status,
        "profile": document["profile"],
        "source_aggregate_sha256": document["source"]["aggregate_sha256"],
        "coverage": document["coverage"],
        "generation": generation,
    }
    output.mkdir(parents=True, exist_ok=True)
    (output / "build.json").write_text(
        stable_json(value), encoding="utf-8", newline="\n"
    )


def _matrix_profiles(args: argparse.Namespace) -> list[str]:
    requested = list(args.profile_ids)
    if not requested:
        scope = load_scope(args.scope)
        primary = scope.get("primary_profile")
        comparisons = scope.get("comparison_profiles", [])
        if isinstance(primary, str) and primary:
            requested.append(primary)
        if isinstance(comparisons, list):
            requested.extend(
                value for value in comparisons if isinstance(value, str) and value
            )
    unique: list[str] = []
    for value in requested:
        if value not in unique:
            unique.append(value)
    if not unique:
        raise ImportFailure("profile matrix selected no profiles")
    return unique


def _render_matrix_markdown(rows: Sequence[Mapping[str, Any]]) -> str:
    lines = [
        "# Classic Macintosh SDK profile matrix",
        "",
        "| Profile | Headers | Failed | Routines | Variables | Macros | Conflicts | Generated bridges | Unsupported |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for row in rows:
        coverage = row["coverage"]
        declarations = coverage["declarations"]
        generation = row.get("generation") or {}
        bridges = generation.get("bridges", {})
        lines.append(
            f"| `{row['profile']}` | {coverage['imported_headers']}/"
            f"{coverage['requested_headers']} | {coverage['failed_headers']} | "
            f"{declarations['routines']} | {declarations['variables']} | "
            f"{declarations['macros']} | {coverage['conflicts']} | "
            f"{bridges.get('generated', 0)} | {generation.get('unsupported', 0)} |"
        )
    return "\n".join(lines) + "\n"


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="llvm-mac68k-sdk",
        description=(
            "Import every selected Universal Interfaces or MPW header, merge "
            "the semantic API/ABI surface, and generate the complete "
            "compatibility SDK."
        ),
    )
    subcommands = parser.add_subparsers(dest="command", required=True)

    importer = subcommands.add_parser(
        "import", help="import the whole SDK into a semantic bundle"
    )
    _add_import_options(importer)
    importer.add_argument("-o", "--output", type=pathlib.Path, required=True)

    builder = subcommands.add_parser(
        "build", help="import and generate one complete SDK profile in one command"
    )
    _add_import_options(builder)
    _add_generation_strictness(builder)
    builder.add_argument("-o", "--output", type=pathlib.Path, required=True)

    matrix = subcommands.add_parser(
        "matrix",
        help="import and generate the complete SDK for every release profile",
    )
    _add_import_options(matrix, repeat_profiles=True)
    _add_generation_strictness(matrix)
    matrix.add_argument("-o", "--output", type=pathlib.Path, required=True)

    validator = subcommands.add_parser("validate", help="validate an SDK bundle")
    validator.add_argument("input", type=pathlib.Path)

    coverage = subcommands.add_parser(
        "coverage", help="render coverage Markdown from an SDK bundle"
    )
    coverage.add_argument("input", type=pathlib.Path)
    coverage.add_argument("-o", "--output", type=pathlib.Path)

    generator = subcommands.add_parser(
        "generate", help="generate the complete header mirror and trap runtime"
    )
    generator.add_argument("input", type=pathlib.Path)
    generator.add_argument("-o", "--output", type=pathlib.Path, required=True)
    _add_generation_strictness(generator)
    generator.add_argument(
        "--allow-incomplete",
        action="store_true",
        help="generate despite failed headers, error diagnostics, or conflicts",
    )
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "import":
            result = _import_complete(args)
            output = _absolute(args.output)
            with _publish_directory(output) as staged:
                write_sdk_bundle(result, staged)
            problems = _coverage_problems(result.document)
            print(f"{output}: {_summary(result.document)}")
            if problems and not args.allow_errors:
                print(
                    "llvm-mac68k-sdk: incomplete import: " + ", ".join(problems),
                    file=sys.stderr,
                )
                return 1
            return 0

        if args.command == "build":
            output = _absolute(args.output)
            result = _import_complete(args)
            problems = _coverage_problems(result.document)
            generated_manifest: Mapping[str, Any] | None = None
            with _publish_directory(output) as staged:
                imported = staged / "imported"
                generated_root = staged / "generated"
                write_sdk_bundle(result, imported)
                if problems and not args.allow_errors:
                    _write_build_manifest(
                        staged,
                        document=result.document,
                        generation=None,
                        status="incomplete-import",
                    )
                else:
                    generated = generate_from_path(imported, generated_root)
                    generated_manifest = generated.manifest
                    _write_build_manifest(
                        staged,
                        document=result.document,
                        generation=generated_manifest,
                        status=_build_status(problems, generated_manifest),
                    )
            if problems and not args.allow_errors:
                print(
                    "llvm-mac68k-sdk: incomplete import: " + ", ".join(problems),
                    file=sys.stderr,
                )
                return 1
            assert generated_manifest is not None
            print(
                f"{output}: {_summary(result.document)}, "
                f"{generated_manifest['bridges'].get('generated', 0)} generated "
                f"bridges, {generated_manifest['unsupported']} unsupported"
            )
            generation_problems = _generation_problems(generated_manifest)
            if generation_problems and args.fail_on_unsupported:
                print(
                    "llvm-mac68k-sdk: incomplete generation: "
                    + ", ".join(generation_problems),
                    file=sys.stderr,
                )
                return 1
            return 0

        if args.command == "matrix":
            output = _absolute(args.output)
            rows: list[dict[str, Any]] = []
            incomplete = False
            with _publish_directory(output) as staged_output:
                for profile in _matrix_profiles(args):
                    local = copy.copy(args)
                    local.profile = profile
                    profile_root = staged_output / profile
                    imported = profile_root / "imported"
                    generated_root = profile_root / "generated"
                    result = _import_complete(local)
                    write_sdk_bundle(result, imported)
                    problems = _coverage_problems(result.document)
                    incomplete = incomplete or bool(problems)
                    generation: Mapping[str, Any] | None = None
                    if not problems or args.allow_errors:
                        generation = generate_from_path(
                            imported, generated_root
                        ).manifest
                    _write_build_manifest(
                        profile_root,
                        document=result.document,
                        generation=generation,
                        status=_build_status(problems, generation),
                    )
                    rows.append(
                        {
                            "profile": profile,
                            "coverage": result.document["coverage"],
                            "source_aggregate_sha256": result.document["source"][
                                "aggregate_sha256"
                            ],
                            "problems": problems,
                            "generation": generation,
                        }
                    )
                    print(f"{output / profile}: {_summary(result.document)}")
                matrix_document = {
                    "format": "llvm-mac68k-sdk-profile-matrix",
                    "version": 1,
                    "profiles": rows,
                }
                (staged_output / "matrix.json").write_text(
                    stable_json(matrix_document), encoding="utf-8", newline="\n"
                )
                (staged_output / "PROFILE_MATRIX.md").write_text(
                    _render_matrix_markdown(rows), encoding="utf-8", newline="\n"
                )
            unsupported = any(
                _generation_problems(row.get("generation")) for row in rows
            )
            if incomplete and not args.allow_errors:
                return 1
            if unsupported and args.fail_on_unsupported:
                return 1
            return 0

        if args.command == "validate":
            document = load_sdk_document(args.input)
            print(f"{args.input}: {_summary(document)}")
            problems = _coverage_problems(document)
            if problems:
                print(
                    "llvm-mac68k-sdk: incomplete bundle: " + ", ".join(problems),
                    file=sys.stderr,
                )
                return 1
            return 0

        if args.command == "generate":
            document = load_sdk_document(args.input)
            problems = _coverage_problems(document)
            if problems and not args.allow_incomplete:
                raise ImportFailure(
                    "refusing to generate an incomplete SDK bundle: "
                    + ", ".join(problems)
                )
            output = _absolute(args.output)
            with _publish_directory(output) as staged:
                generated = generate_from_path(args.input, staged)
            print(
                f"{output}: {generated.manifest['headers']} headers, "
                f"{generated.manifest['bridges'].get('generated', 0)} generated "
                f"bridges, {generated.manifest['unsupported']} unsupported "
                "declarations"
            )
            generation_problems = _generation_problems(generated.manifest)
            if generation_problems and args.fail_on_unsupported:
                print(
                    "llvm-mac68k-sdk: incomplete generation: "
                    + ", ".join(generation_problems),
                    file=sys.stderr,
                )
                return 1
            return 0

        document = load_sdk_document(args.input)
        text = render_coverage(document)
        if args.output is None:
            sys.stdout.write(text)
        else:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(text, encoding="utf-8", newline="\n")
        return 0
    except ImportFailure as error:
        parser.exit(1, f"llvm-mac68k-sdk: error: {error}\n")


if __name__ == "__main__":
    raise SystemExit(main())
