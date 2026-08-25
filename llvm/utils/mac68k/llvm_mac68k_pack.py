#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Package a static M68k ELF image as a classic Mac OS application."""

from __future__ import annotations

import argparse
import datetime as _datetime
import pathlib
from collections.abc import Iterable, Sequence

# Re-export the format vocabulary so the script remains useful as a small Python
# library and unit tests can inspect its contracts without private imports.
from mac68k_appledouble import write_appledouble_pair
from mac68k_applesingle import build_applesingle
from mac68k_binhex import build_binhex
from mac68k_common import (
    EM_68K,
    ET_EXEC,
    R_68K_NONE,
    R_68K_8,
    R_68K_16,
    R_68K_32,
    R_68K_PC16,
    R_68K_PC32,
    R_68K_PC8,
    R_68K_PLT16,
    R_68K_PLT32,
    R_68K_PLT8,
    SHF_ALLOC,
    SHF_EXECINSTR,
    SHF_WRITE,
    SHN_ABS,
    SHN_UNDEF,
    SHT_NOBITS,
    SHT_NULL,
    SHT_PROGBITS,
    SHT_RELA,
    SHT_STRTAB,
    SHT_SYMTAB,
    STT_SECTION,
    PackError,
    _MACBINARY_II_VERSION,
    _MAC_EPOCH,
    _RUNTIME_HEADER,
    _RUNTIME_HEADER_SIZE,
    _RUNTIME_MAGIC,
    _RUNTIME_VERSION,
    _SEGMENT_HEADER_SIZE,
)
from mac68k_elf import ELF32M68k, ELFRelocation, ELFSection, ELFSymbol
from mac68k_formats import (
    Resource,
    _mac_time,
    build_code_resources,
    build_macbinary,
    build_resource_fork,
    build_runtime_image,
    build_size_resource,
    macbinary_crc,
    source_date_epoch,
)
from mac68k_resources import merge_resources

# These formats produce one byte stream and therefore fit a conventional linker
# output. AppleDouble is intentionally exposed by the standalone packer because
# it produces a raw data-fork file plus a sibling ``._name`` header file.
_CONTAINER_FORMATS = (
    "macbinary",
    "macbinary2",
    "applesingle",
    "binhex",
    "resource-fork",
)
_PACKER_FORMATS = (*_CONTAINER_FORMATS, "appledouble")


def package_elf(
    elf: ELF32M68k,
    *,
    name: str,
    creator: str,
    preferred_size: int,
    minimum_size: int,
    size_flags: int,
    resource_forks: Iterable[bytes] = (),
    allow_unsafe_relocations: bool = False,
    timestamp: _datetime.datetime | None = None,
) -> tuple[bytes, bytes]:
    image, entry_in_image, rebases = elf.extract_runtime_image(
        allow_unsafe_relocations=allow_unsafe_relocations
    )
    runtime = build_runtime_image(image, rebases)
    entry_offset = _SEGMENT_HEADER_SIZE + _RUNTIME_HEADER_SIZE + entry_in_image
    code0, code1 = build_code_resources(runtime, entry_offset)
    size = build_size_resource(
        preferred_size=preferred_size,
        minimum_size=minimum_size,
        flags=size_flags,
    )
    resources = merge_resources((code0, code1, size), resource_forks)
    resource_fork = build_resource_fork(resources)
    macbinary = build_macbinary(
        resource_fork,
        name=name,
        creator=creator,
        file_type="APPL",
        created=timestamp,
        modified=timestamp,
    )
    return resource_fork, macbinary


def build_container(
    resource_fork: bytes,
    macbinary: bytes,
    *,
    container_format: str,
    name: str,
    creator: str,
    timestamp: _datetime.datetime | None,
) -> bytes:
    if container_format == "macbinary":
        return macbinary
    if container_format == "macbinary2":
        return build_macbinary(
            resource_fork,
            name=name,
            creator=creator,
            file_type="APPL",
            version=_MACBINARY_II_VERSION,
            created=timestamp,
            modified=timestamp,
        )
    if container_format == "applesingle":
        return build_applesingle(
            resource_fork,
            name=name,
            creator=creator,
            file_type="APPL",
            created=timestamp,
            modified=timestamp,
        )
    if container_format == "binhex":
        return build_binhex(
            resource_fork,
            name=name,
            creator=creator,
            file_type="APPL",
        )
    if container_format == "resource-fork":
        return resource_fork
    raise PackError(f"unsupported single-file classic Mac format {container_format!r}")


def write_output(
    output_path: pathlib.Path,
    resource_fork: bytes,
    macbinary: bytes,
    *,
    container_format: str,
    name: str,
    creator: str,
    timestamp: _datetime.datetime | None,
) -> tuple[pathlib.Path, ...]:
    """Write one container or an AppleDouble data/header pair.

    Classic Segment Manager applications have an empty data fork, so the
    AppleDouble primary file is intentionally empty and the executable resource
    fork lives in the conventional sibling ``._name`` header file.
    """

    if container_format == "appledouble":
        header_path = write_appledouble_pair(
            output_path,
            resource_fork,
            name=name,
            creator=creator,
            file_type="APPL",
            created=timestamp,
            modified=timestamp,
        )
        return output_path, header_path

    output = build_container(
        resource_fork,
        macbinary,
        container_format=container_format,
        name=name,
        creator=creator,
        timestamp=timestamp,
    )
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_bytes(output)
    return (output_path,)


def _int_argument(text: str) -> int:
    try:
        return int(text, 0)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(f"invalid integer: {text!r}") from exc


def build_argument_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="llvm-mac68k-pack",
        description=(
            "Serialize a linked M68k ELF runtime image into classic Mac OS CODE "
            "resources and a transport container."
        ),
    )
    parser.add_argument("input", type=pathlib.Path, help="linked ELF32 M68k image")
    parser.add_argument(
        "-o", "--output", type=pathlib.Path, required=True, help="output file"
    )
    parser.add_argument(
        "--format",
        choices=_PACKER_FORMATS,
        default="macbinary",
        help=(
            "output representation: MacBinary III (macbinary, default), "
            "MacBinary II (macbinary2), AppleSingle, BinHex 4.0 text, "
            "AppleDouble paired files, or a raw resource fork"
        ),
    )
    parser.add_argument(
        "--input-resource-fork",
        action="append",
        default=[],
        type=pathlib.Path,
        metavar="PATH",
        help=(
            "merge all resources from PATH; may be repeated (generated CODE and "
            "SIZE resources cannot be replaced)"
        ),
    )
    parser.add_argument(
        "--resource-fork",
        type=pathlib.Path,
        help="also write the final merged resource fork to this path",
    )
    parser.add_argument(
        "--name",
        help="classic filename stored in the container (defaults to output stem)",
    )
    parser.add_argument(
        "--creator",
        default="LLVM",
        help="four-character Finder creator code (default: LLVM)",
    )
    parser.add_argument(
        "--preferred-size",
        type=_int_argument,
        default=512 * 1024,
        help="preferred application partition size (default: 524288)",
    )
    parser.add_argument(
        "--minimum-size",
        type=_int_argument,
        default=128 * 1024,
        help="minimum application partition size (default: 131072)",
    )
    parser.add_argument(
        "--size-flags",
        type=_int_argument,
        default=0,
        help="raw 16-bit SIZE resource flags (default: 0)",
    )
    parser.add_argument(
        "--allow-unsafe-relocations",
        action="store_true",
        help=(
            "permit unmodelled absolute/GOT relocations (dangerous; internal "
            "R_68K_32 references are handled automatically)"
        ),
    )
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = build_argument_parser()
    args = parser.parse_args(argv)
    name = args.name or args.output.stem
    try:
        timestamp = source_date_epoch()
        elf = ELF32M68k.read(args.input)
        resource_forks = tuple(path.read_bytes() for path in args.input_resource_fork)
        resource_fork, macbinary = package_elf(
            elf,
            name=name,
            creator=args.creator,
            preferred_size=args.preferred_size,
            minimum_size=args.minimum_size,
            size_flags=args.size_flags,
            resource_forks=resource_forks,
            allow_unsafe_relocations=args.allow_unsafe_relocations,
            timestamp=timestamp,
        )
        write_output(
            args.output,
            resource_fork,
            macbinary,
            container_format=args.format,
            name=name,
            creator=args.creator,
            timestamp=timestamp,
        )
        if args.resource_fork is not None:
            args.resource_fork.parent.mkdir(parents=True, exist_ok=True)
            args.resource_fork.write_bytes(resource_fork)
    except (PackError, OSError) as exc:
        parser.exit(1, f"llvm-mac68k-pack: error: {exc}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
