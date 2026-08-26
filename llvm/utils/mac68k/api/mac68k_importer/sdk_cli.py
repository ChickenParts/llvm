#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

"""Import and audit an entire classic Macintosh SDK in one command."""

from __future__ import annotations

import argparse
import os
import pathlib
import sys
from collections.abc import Sequence

from .cli import import_header
from .common import ImportFailure
from .sdk import (
    import_sdk,
    load_sdk_document,
    render_coverage,
    write_sdk_bundle,
)
from .sdk_enrich import enrich_document
from .sdkgen import generate_from_path


def _add_import_options(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--clang", default="clang")
    parser.add_argument("--sdk-root", type=pathlib.Path, required=True)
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
        help="write the complete bundle and return success despite failures",
    )


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="llvm-mac68k-sdk",
        description=(
            "Import every selected Universal Interfaces or MPW header, merge "
            "the semantic API/ABI surface, and emit deterministic coverage."
        ),
    )
    subcommands = parser.add_subparsers(dest="command", required=True)

    importer = subcommands.add_parser(
        "import", help="import the whole SDK into a semantic bundle"
    )
    _add_import_options(importer)
    importer.add_argument("-o", "--output", type=pathlib.Path, required=True)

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
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "import":
            def import_complete_header(local_args: argparse.Namespace):
                return enrich_document(local_args, import_header(local_args))

            result = import_sdk(args, import_complete_header)
            write_sdk_bundle(result, args.output.resolve())
            coverage = result.document["coverage"]
            print(
                f"{args.output}: {coverage['imported_headers']}/"
                f"{coverage['requested_headers']} headers, "
                f"{coverage['declarations']['routines']} routines, "
                f"{coverage['conflicts']} conflicts"
            )
            return 0 if args.allow_errors or not result.has_errors else 1
        if args.command == "validate":
            document = load_sdk_document(args.input)
            coverage = document["coverage"]
            print(
                f"{args.input}: {coverage['imported_headers']} headers, "
                f"{coverage['declarations']['typedefs']} typedefs, "
                f"{coverage['declarations']['records']} records, "
                f"{coverage['declarations']['enums']} enums, "
                f"{coverage['declarations']['routines']} routines, "
                f"{coverage['declarations']['variables']} variables, "
                f"{coverage['declarations']['macros']} macros"
            )
            return 0
        if args.command == "generate":
            generated = generate_from_path(args.input, args.output.resolve())
            print(
                f"{args.output}: {generated.manifest['headers']} headers, "
                f"{generated.manifest['bridges'].get('generated', 0)} generated bridges, "
                f"{generated.manifest['unsupported']} unsupported declarations"
            )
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
