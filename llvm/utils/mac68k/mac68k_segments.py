#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Command-line frontend for classic Macintosh near-model CODE segments."""

from __future__ import annotations

import argparse
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
from collections.abc import Sequence

from mac68k_common import PackError
from mac68k_segment_code import (
    build_segmented_code_resources,
    verify_segmented_resource_fork,
)
from mac68k_segment_container import (
    ContainerImage,
    read_container,
    repack_application,
    write_container,
)
from mac68k_segment_elf import (
    LinkedSegment,
    ResolvedExport,
    link_segment,
    resolve_manifest,
    resolve_resident_exports,
    resolve_segment,
)
from mac68k_segment_manifest import (
    SegmentExport,
    SegmentImport,
    SegmentManifest,
    SegmentSpec,
    generate_import_stub_assembly,
    generate_stub_assembly,
    jump_table_entries,
    load_manifest,
)

_IMPORT_COMPILE_FLAGS = (
    "--target=m68k-unknown-elf",
    "-mcpu=M68000",
    "-ffreestanding",
    "-ffixed-a4",
    "-ffixed-a5",
    "-fno-pic",
)


def _find_tool(
    explicit: str | None,
    environment: str,
    names: Sequence[str],
) -> str:
    if explicit:
        return explicit
    configured = os.environ.get(environment)
    if configured:
        return configured
    for name in names:
        path = shutil.which(name)
        if path:
            return path
    raise PackError(
        f"unable to find {' or '.join(names)}; pass an explicit path "
        f"or set {environment}"
    )


def _run(command: Sequence[str], *, echo: bool) -> None:
    if echo:
        print("+ " + " ".join(command), file=sys.stderr)
    process = subprocess.run(command, check=False)
    if process.returncode:
        raise PackError(
            f"command exited with status {process.returncode}: "
            f"{command[0]}"
        )


def _manifest_argument(text: str) -> SegmentManifest:
    try:
        return load_manifest(pathlib.Path(text))
    except PackError as error:
        raise argparse.ArgumentTypeError(str(error)) from error


def _compile_import_stubs(
    manifest: SegmentManifest,
    spec: SegmentSpec,
    *,
    clang: str,
    temporary: pathlib.Path,
    echo: bool,
) -> pathlib.Path | None:
    """Assemble one segment's local A5 veneers for imported public entries."""

    assembly = generate_import_stub_assembly(
        manifest, spec.segment_id
    )
    if not assembly:
        return None

    source = temporary / f"mac68k-segment-{spec.segment_id}-imports.s"
    output = temporary / f"mac68k-segment-{spec.segment_id}-imports.o"
    source.write_text(assembly, encoding="utf-8")
    _run(
        [
            clang,
            *_IMPORT_COMPILE_FLAGS,
            "-c",
            str(source),
            "-o",
            str(output),
        ],
        echo=echo,
    )
    return output


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="llvm-mac68k-segment",
        description=(
            "Build and inspect classic Macintosh near-model CODE segments"
        ),
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    stubs = subparsers.add_parser(
        "stubs", help="generate resident A5 jump-table veneers"
    )
    stubs.add_argument("manifest", type=_manifest_argument)
    stubs.add_argument(
        "-o", "--output", type=pathlib.Path, required=True
    )

    imports = subparsers.add_parser(
        "imports",
        help="generate one extension segment's local import veneers",
    )
    imports.add_argument("manifest", type=_manifest_argument)
    imports.add_argument("--segment", type=int, required=True)
    imports.add_argument(
        "-o", "--output", type=pathlib.Path, required=True
    )

    link = subparsers.add_parser(
        "link", help="link and validate one extension segment"
    )
    link.add_argument("manifest", type=_manifest_argument)
    link.add_argument("--segment", type=int, required=True)
    link.add_argument("--clang")
    link.add_argument("--ld-lld")
    link.add_argument("--script", type=pathlib.Path)
    link.add_argument("--print-commands", action="store_true")
    link.add_argument("inputs", nargs=argparse.REMAINDER)

    pack_parser = subparsers.add_parser(
        "pack", help="add manifest segments to a base application"
    )
    pack_parser.add_argument("input", type=pathlib.Path)
    pack_parser.add_argument("manifest", type=_manifest_argument)
    pack_parser.add_argument(
        "-o", "--output", type=pathlib.Path, required=True
    )
    pack_parser.add_argument(
        "--format",
        choices=(
            "macbinary",
            "macbinary2",
            "applesingle",
            "appledouble",
            "resource-fork",
        ),
    )
    pack_parser.add_argument("--name")
    pack_parser.add_argument("--creator")

    verify = subparsers.add_parser(
        "verify", help="verify a segmented application"
    )
    verify.add_argument("input", type=pathlib.Path)
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    try:
        args = _parser().parse_args(argv)

        if args.command == "stubs":
            assembly = generate_stub_assembly(args.manifest)
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(assembly, encoding="utf-8")
            return 0

        if args.command == "imports":
            assembly = generate_import_stub_assembly(
                args.manifest, args.segment
            )
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(assembly, encoding="utf-8")
            return 0

        if args.command == "link":
            spec = args.manifest.segment(args.segment)
            inputs = list(args.inputs)
            if inputs[:1] == ["--"]:
                inputs.pop(0)

            script = args.script or pathlib.Path(
                __file__
            ).resolve().with_name("mac68k-segment.ld")
            linker = _find_tool(
                args.ld_lld,
                "MAC68K_LD_LLD",
                ("ld.lld", "lld"),
            )

            with tempfile.TemporaryDirectory(
                prefix=f"mac68k-segment-{spec.segment_id}-"
            ) as temporary_name:
                temporary = pathlib.Path(temporary_name)
                if spec.imports:
                    clang = _find_tool(
                        args.clang,
                        "MAC68K_CLANG",
                        ("clang",),
                    )
                    import_object = _compile_import_stubs(
                        args.manifest,
                        spec,
                        clang=clang,
                        temporary=temporary,
                        echo=args.print_commands,
                    )
                    assert import_object is not None
                    inputs.append(str(import_object))

                linked = link_segment(
                    spec,
                    inputs,
                    linker=linker,
                    script=script,
                    echo=args.print_commands,
                )

            print(
                f"CODE {linked.segment_id}: {len(linked.payload)} "
                f"payload bytes, {len(linked.exports)} exports, "
                f"{len(spec.imports)} imports"
            )
            return 0

        if args.command == "pack":
            if args.manifest.resident_exports:
                raise PackError(
                    "low-level pack cannot resolve resident_exports; "
                    "use clang -Wl,--mac68k-segment-manifest or omit them"
                )
            base = read_container(args.input)
            resource_fork, linked = repack_application(
                base, args.manifest
            )
            segment_count, entry_count = (
                verify_segmented_resource_fork(resource_fork)
            )
            output_format = args.format or base.container_format
            written = write_container(
                args.output,
                resource_fork,
                container_format=output_format,
                name=args.name or base.name,
                creator=args.creator or base.creator,
                finder_flags=base.finder_flags,
            )
            print(
                f"{', '.join(str(path) for path in written)}: "
                f"{segment_count} CODE segments, "
                f"{entry_count} jump-table entries, "
                f"{sum(len(segment.payload) for segment in linked)} "
                "extension bytes"
            )
            return 0

        if args.command == "verify":
            container = read_container(args.input)
            segment_count, entry_count = (
                verify_segmented_resource_fork(
                    container.resource_fork
                )
            )
            print(
                f"{args.input}: {container.container_format} "
                f"{container.name!r}, {segment_count} CODE segments, "
                f"{entry_count} jump-table entries"
            )
            return 0

        raise AssertionError(f"unknown command {args.command}")
    except (PackError, OSError) as error:
        print(
            f"llvm-mac68k-segment: error: {error}",
            file=sys.stderr,
        )
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
