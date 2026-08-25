#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Create and inspect HFS Standard deployment images for classic Mac apps."""

from __future__ import annotations

import argparse
import datetime as _datetime
import pathlib
import struct
import sys
from collections.abc import Sequence

from mac68k_common import PackError
from mac68k_dc42 import build_dc42, looks_like_dc42, parse_dc42
from mac68k_formats import source_date_epoch
from mac68k_segment_container import ContainerImage, read_container

_THIRD_PARTY = pathlib.Path(__file__).resolve().with_name("third_party")
if str(_THIRD_PARTY) not in sys.path:
    sys.path.insert(0, str(_THIRD_PARTY))

try:
    from machfs import BadNameError, File, OutOfSpaceError, Volume
except ImportError as error:
    raise RuntimeError(
        "classic Mac HFS support is incomplete: vendored machfs was not found"
    ) from error

_MAC_EPOCH = _datetime.datetime(1904, 1, 1, tzinfo=_datetime.timezone.utc)
_SIZE_ALIASES = {
    "400k": 400 * 1024,
    "720k": 720 * 1024,
    "800k": 800 * 1024,
    "1440k": 1440 * 1024,
    "1.44m": 1440 * 1024,
}


def _name(text: str, *, limit: int, description: str) -> str:
    if not isinstance(text, str):
        raise PackError(f"{description} must be a string")
    if ":" in text or "\0" in text:
        raise PackError(f"{description} contains a forbidden HFS character")
    try:
        encoded = text.encode("mac_roman")
    except UnicodeEncodeError as error:
        raise PackError(
            f"{description} is not representable in MacRoman: {text!r}"
        ) from error
    if not 1 <= len(encoded) <= limit:
        raise PackError(
            f"{description} must contain 1..{limit} MacRoman bytes"
        )
    return text


def _fourcc(text: str, description: str) -> bytes:
    try:
        encoded = text.encode("mac_roman")
    except UnicodeEncodeError as error:
        raise PackError(f"{description} is not representable in MacRoman") from error
    if len(encoded) != 4:
        raise PackError(f"{description} must contain exactly four MacRoman bytes")
    return encoded


def _timestamp() -> int:
    configured = source_date_epoch()
    if configured is None:
        return 0
    seconds = int((configured - _MAC_EPOCH).total_seconds())
    if not 0 <= seconds <= 0xFFFFFFFF:
        raise PackError("SOURCE_DATE_EPOCH is outside the HFS timestamp range")
    return seconds


def _parse_size(text: str) -> int:
    normalized = text.strip().lower()
    if normalized in _SIZE_ALIASES:
        return _SIZE_ALIASES[normalized]
    try:
        size = int(normalized, 0)
    except ValueError as error:
        raise argparse.ArgumentTypeError(
            f"invalid HFS image size {text!r}"
        ) from error
    if size < 400 * 1024 or size % 512:
        raise argparse.ArgumentTypeError(
            "HFS image size must be at least 400K and divisible by 512"
        )
    return size


def build_hfs_application(
    application: ContainerImage,
    *,
    size: int,
    volume_name: str,
    file_name: str,
) -> bytes:
    """Place one resource-fork application in a deterministic HFS volume."""

    if size < 400 * 1024 or size % 512:
        raise PackError("HFS image size must be at least 400K and divisible by 512")
    volume_name = _name(volume_name, limit=27, description="HFS volume name")
    file_name = _name(file_name, limit=31, description="HFS application name")
    creator = _fourcc(application.creator, "application creator")
    if not 0 <= application.finder_flags <= 0xFFFF:
        raise PackError("application Finder flags do not fit in 16 bits")

    timestamp = _timestamp()
    volume = Volume()
    volume.name = volume_name
    volume.crdate = volume.mddate = volume.bkdate = timestamp

    app = File()
    app.type = b"APPL"
    app.creator = creator
    app.flags = application.finder_flags
    app.data = bytearray()
    app.rsrc = bytearray(application.resource_fork)
    app.crdate = app.mddate = app.bkdate = timestamp
    volume[file_name] = app

    try:
        image = volume.write(
            size=size,
            align=512,
            desktopdb=False,
            bootable=False,
            sparse=False,
        )
    except (BadNameError, OutOfSpaceError, ValueError) as error:
        raise PackError(f"cannot construct HFS image: {error}") from error

    if len(image) != size:
        raise PackError("HFS writer returned an image with the wrong size")
    verify_hfs_application(
        image,
        file_name=file_name,
        expected_resource_fork=application.resource_fork,
        expected_creator=creator,
        expected_finder_flags=application.finder_flags,
    )
    return image


def _root_applications(volume: Volume) -> list[tuple[str, File]]:
    return [
        (name, child)
        for name, child in volume.items()
        if isinstance(child, File) and bytes(child.type) == b"APPL"
    ]


def verify_hfs_application(
    image: bytes,
    *,
    file_name: str | None = None,
    expected_resource_fork: bytes | None = None,
    expected_creator: bytes | None = None,
    expected_finder_flags: int | None = None,
) -> tuple[str, File]:
    """Read an HFS image back and locate its root-level application."""

    if len(image) < 400 * 1024 or len(image) % 512:
        raise PackError("raw HFS image has an invalid byte length")
    volume = Volume()
    try:
        volume.read(image)
    except (KeyError, ValueError, struct.error) as error:
        raise PackError(f"invalid HFS Standard image: {error}") from error

    if file_name is None:
        applications = _root_applications(volume)
        if len(applications) != 1:
            raise PackError(
                "HFS image must contain exactly one root-level APPL file"
            )
        file_name, app = applications[0]
    else:
        try:
            app = volume[file_name]
        except KeyError as error:
            raise PackError(
                f"HFS image has no root-level file {file_name!r}"
            ) from error
        if not isinstance(app, File) or bytes(app.type) != b"APPL":
            raise PackError(f"HFS entry {file_name!r} is not an application")

    if bytes(app.data):
        raise PackError("HFS application unexpectedly has a data fork")
    if expected_resource_fork is not None and bytes(app.rsrc) != expected_resource_fork:
        raise PackError("HFS application resource fork does not match its input")
    if expected_creator is not None and bytes(app.creator) != expected_creator:
        raise PackError("HFS application creator code does not match its input")
    if expected_finder_flags is not None and app.flags != expected_finder_flags:
        raise PackError("HFS application Finder flags do not match its input")
    return file_name, app


def _format_from_output(path: pathlib.Path, requested: str | None) -> str:
    if requested is not None:
        return requested
    return "dc42" if path.suffix.lower() in {".dc42", ".image", ".img"} else "hfs"


def create_image(
    input_path: pathlib.Path,
    output_path: pathlib.Path,
    *,
    size: int,
    volume_name: str,
    file_name: str | None,
    output_format: str | None,
) -> tuple[str, int]:
    application = read_container(input_path)
    file_name = file_name or application.name
    raw = build_hfs_application(
        application,
        size=size,
        volume_name=volume_name,
        file_name=file_name,
    )
    selected = _format_from_output(output_path, output_format)
    payload = (
        build_dc42(raw, name=volume_name)
        if selected == "dc42"
        else raw
    )
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_bytes(payload)
    return selected, len(payload)


def verify_image(path: pathlib.Path) -> str:
    try:
        blob = path.read_bytes()
    except OSError as error:
        raise PackError(f"cannot read {path}: {error}") from error

    if looks_like_dc42(blob):
        container = parse_dc42(blob)
        raw = container.data
        image_format = "Disk Copy 4.2"
        volume_label = container.name
    else:
        raw = blob
        image_format = "raw HFS"
        volume_label = path.stem

    file_name, app = verify_hfs_application(raw)
    creator = bytes(app.creator).decode("mac_roman", errors="replace")
    return (
        f"{path}: {image_format} {volume_label!r}, {len(raw)} bytes, "
        f"application {file_name!r}, creator {creator!r}, "
        f"resource fork {len(app.rsrc)} bytes"
    )


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="llvm-mac68k-image",
        description="Create and verify HFS Standard deployment images",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    create = subparsers.add_parser(
        "create", help="place a packaged application in a new HFS image"
    )
    create.add_argument("input", type=pathlib.Path)
    create.add_argument("-o", "--output", type=pathlib.Path, required=True)
    create.add_argument("--size", type=_parse_size, default=800 * 1024)
    create.add_argument("--volume-name", default="LLVM Mac 68K")
    create.add_argument("--file-name")
    create.add_argument("--format", choices=("hfs", "dc42"))

    verify = subparsers.add_parser(
        "verify", help="read back a raw HFS or Disk Copy 4.2 image"
    )
    verify.add_argument("input", type=pathlib.Path)
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    args = _parser().parse_args(argv)
    try:
        if args.command == "create":
            image_format, size = create_image(
                args.input,
                args.output,
                size=args.size,
                volume_name=args.volume_name,
                file_name=args.file_name,
                output_format=args.format,
            )
            print(f"{args.output}: {image_format}, {size} bytes")
            return 0
        if args.command == "verify":
            print(verify_image(args.input))
            return 0
        raise AssertionError(f"unknown command {args.command}")
    except (PackError, OSError) as error:
        print(f"llvm-mac68k-image: error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
