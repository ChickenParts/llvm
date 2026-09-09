# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""AppleDouble version 2 serialization, parsing, and paired-file output."""

from __future__ import annotations

import dataclasses
import datetime as _datetime
import pathlib
import struct
from collections.abc import Iterable

from mac68k_common import (
    PackError,
    _APPLEDOUBLE_MAGIC,
    _APPLESINGLE_DATA_FORK,
    _APPLESINGLE_EPOCH,
    _APPLESINGLE_FILE_DATES,
    _APPLESINGLE_FINDER_INFO,
    _APPLESINGLE_REAL_NAME,
    _APPLESINGLE_RESOURCE_FORK,
    _APPLESINGLE_VERSION,
)

_HEADER = struct.Struct(">II16sH")
_DESCRIPTOR = struct.Struct(">III")
_FILE_DATES = struct.Struct(">iiii")
_FINDER_INFO = struct.Struct(">4s4sHhhh16s")
_UNKNOWN_DATE = -(1 << 31)


@dataclasses.dataclass(frozen=True)
class AppleDoubleEntry:
    entry_id: int
    data: bytes

    def __post_init__(self) -> None:
        if not 1 <= self.entry_id <= 0xFFFFFFFF:
            raise PackError(f"invalid AppleDouble entry ID {self.entry_id}")
        if self.entry_id == _APPLESINGLE_DATA_FORK:
            raise PackError("AppleDouble headers must not contain a data fork entry")
        if len(self.data) > 0xFFFFFFFF:
            raise PackError("AppleDouble entry length exceeds 32 bits")


@dataclasses.dataclass(frozen=True)
class AppleDoubleFile:
    entries: dict[int, bytes]

    @property
    def resource_fork(self) -> bytes:
        try:
            return self.entries[_APPLESINGLE_RESOURCE_FORK]
        except KeyError as error:
            raise PackError("AppleDouble header has no resource fork entry") from error

    @property
    def real_name(self) -> str | None:
        data = self.entries.get(_APPLESINGLE_REAL_NAME)
        if data is None:
            return None
        return data.decode("mac_roman", errors="replace")


def _align(value: int, alignment: int) -> int:
    return (value + alignment - 1) & -alignment


def _fourcc(text: str, label: str) -> bytes:
    try:
        encoded = text.encode("mac_roman")
    except UnicodeEncodeError as error:
        raise PackError(f"{label} must be encodable as MacRoman") from error
    if len(encoded) != 4:
        raise PackError(f"{label} must contain exactly four MacRoman bytes")
    return encoded


def _real_name(name: str) -> bytes:
    try:
        encoded = name.encode("mac_roman")
    except UnicodeEncodeError as error:
        raise PackError("AppleDouble real name must be encodable as MacRoman") from error
    if not 1 <= len(encoded) <= 63:
        raise PackError("AppleDouble real name must contain 1 to 63 MacRoman bytes")
    return encoded


def _file_date(value: _datetime.datetime) -> int:
    if value.tzinfo is None:
        value = value.replace(tzinfo=_datetime.timezone.utc)
    seconds = int(
        (value.astimezone(_datetime.timezone.utc) - _APPLESINGLE_EPOCH).total_seconds()
    )
    if not -(1 << 31) <= seconds < (1 << 31):
        raise PackError("AppleDouble timestamp is outside the signed 32-bit range")
    return seconds


def _build_entries(
    resource_fork: bytes,
    *,
    name: str,
    file_type: str,
    creator: str,
    finder_flags: int,
    created: _datetime.datetime | None,
    modified: _datetime.datetime | None,
) -> tuple[AppleDoubleEntry, ...]:
    if len(resource_fork) > 0xFFFFFFFF:
        raise PackError("AppleDouble resource-fork length exceeds 32 bits")
    if not 0 <= finder_flags <= 0xFFFF:
        raise PackError("Finder flags must fit in an unsigned 16-bit integer")

    now = _datetime.datetime.now(tz=_datetime.timezone.utc)
    created = created or now
    modified = modified or created
    finder_info = _FINDER_INFO.pack(
        _fourcc(file_type, "file type"),
        _fourcc(creator, "creator code"),
        finder_flags,
        0,
        0,
        0,
        bytes(16),
    )
    file_dates = _FILE_DATES.pack(
        _file_date(created),
        _file_date(modified),
        _UNKNOWN_DATE,
        _UNKNOWN_DATE,
    )

    # RFC 1740 recommends placing the resource fork last because it is the
    # header entry most likely to grow. The data fork lives in its own file.
    return (
        AppleDoubleEntry(_APPLESINGLE_FINDER_INFO, finder_info),
        AppleDoubleEntry(_APPLESINGLE_FILE_DATES, file_dates),
        AppleDoubleEntry(_APPLESINGLE_REAL_NAME, _real_name(name)),
        AppleDoubleEntry(_APPLESINGLE_RESOURCE_FORK, resource_fork),
    )


def build_appledouble(
    resource_fork: bytes,
    *,
    name: str,
    file_type: str = "APPL",
    creator: str = "LLVM",
    finder_flags: int = 0,
    created: _datetime.datetime | None = None,
    modified: _datetime.datetime | None = None,
) -> bytes:
    """Build an AppleDouble version 2 header file.

    The returned bytes are the metadata/header half only. Use
    :func:`write_appledouble_pair` to write the raw data fork and conventional
    ``._name`` header sidecar together.
    """

    entries = _build_entries(
        resource_fork,
        name=name,
        file_type=file_type,
        creator=creator,
        finder_flags=finder_flags,
        created=created,
        modified=modified,
    )
    descriptor_end = _HEADER.size + len(entries) * _DESCRIPTOR.size
    cursor = descriptor_end
    descriptors = bytearray()
    payload = bytearray()
    for entry in entries:
        aligned = _align(cursor, 4)
        payload += bytes(aligned - cursor)
        cursor = aligned
        descriptors += _DESCRIPTOR.pack(entry.entry_id, cursor, len(entry.data))
        payload += entry.data
        cursor += len(entry.data)
        if cursor > 0xFFFFFFFF:
            raise PackError("AppleDouble header length exceeds 32 bits")

    return (
        _HEADER.pack(
            _APPLEDOUBLE_MAGIC,
            _APPLESINGLE_VERSION,
            bytes(16),
            len(entries),
        )
        + descriptors
        + payload
    )


def appledouble_header_path(data_path: pathlib.Path) -> pathlib.Path:
    """Return the conventional ``._name`` sidecar path for a data-fork file."""

    if data_path.name.startswith("._"):
        raise PackError("AppleDouble data-fork path must not begin with '._'")
    return data_path.with_name("._" + data_path.name)


def write_appledouble_pair(
    data_path: pathlib.Path,
    resource_fork: bytes,
    *,
    name: str,
    file_type: str = "APPL",
    creator: str = "LLVM",
    data_fork: bytes = b"",
    finder_flags: int = 0,
    created: _datetime.datetime | None = None,
    modified: _datetime.datetime | None = None,
) -> pathlib.Path:
    """Write an AppleDouble data file and its ``._name`` header sidecar."""

    data_path.parent.mkdir(parents=True, exist_ok=True)
    header_path = appledouble_header_path(data_path)
    data_path.write_bytes(data_fork)
    header_path.write_bytes(
        build_appledouble(
            resource_fork,
            name=name,
            file_type=file_type,
            creator=creator,
            finder_flags=finder_flags,
            created=created,
            modified=modified,
        )
    )
    return header_path


def _validate_nonoverlap(
    ranges: Iterable[tuple[int, int, int]], descriptor_end: int
) -> None:
    previous_end = descriptor_end
    for offset, length, entry_id in sorted(ranges):
        if offset < descriptor_end:
            raise PackError(
                f"AppleDouble entry {entry_id} overlaps the header or descriptors"
            )
        if length and offset < previous_end:
            raise PackError(f"overlapping AppleDouble entry {entry_id}")
        previous_end = max(previous_end, offset + length)


def parse_appledouble(data: bytes) -> AppleDoubleFile:
    """Parse and structurally validate an AppleDouble version 2 header."""

    if len(data) < _HEADER.size:
        raise PackError("truncated AppleDouble header")
    magic, version, filler, entry_count = _HEADER.unpack_from(data)
    if magic != _APPLEDOUBLE_MAGIC:
        raise PackError(f"invalid AppleDouble magic 0x{magic:08x}")
    if version != _APPLESINGLE_VERSION:
        raise PackError(f"unsupported AppleDouble version 0x{version:08x}")
    if filler != bytes(16):
        raise PackError("AppleDouble filler is not zero")

    descriptor_end = _HEADER.size + entry_count * _DESCRIPTOR.size
    if descriptor_end > len(data):
        raise PackError("truncated AppleDouble entry descriptor table")

    entries: dict[int, bytes] = {}
    ranges: list[tuple[int, int, int]] = []
    for index in range(entry_count):
        descriptor_offset = _HEADER.size + index * _DESCRIPTOR.size
        entry_id, offset, length = _DESCRIPTOR.unpack_from(data, descriptor_offset)
        if entry_id == 0:
            raise PackError("AppleDouble entry ID 0 is invalid")
        if entry_id == _APPLESINGLE_DATA_FORK:
            raise PackError("AppleDouble header contains a forbidden data fork entry")
        if entry_id in entries:
            raise PackError(f"duplicate AppleDouble entry ID {entry_id}")
        if offset > len(data) or length > len(data) - offset:
            raise PackError(f"truncated AppleDouble entry {entry_id}")
        entries[entry_id] = data[offset : offset + length]
        ranges.append((offset, length, entry_id))

    _validate_nonoverlap(ranges, descriptor_end)

    if _APPLESINGLE_RESOURCE_FORK not in entries:
        raise PackError("AppleDouble header has no resource fork entry")
    dates = entries.get(_APPLESINGLE_FILE_DATES)
    if dates is not None and len(dates) != _FILE_DATES.size:
        raise PackError("AppleDouble File Dates entry must be 16 bytes")
    finder = entries.get(_APPLESINGLE_FINDER_INFO)
    if finder is not None and len(finder) != _FINDER_INFO.size:
        raise PackError("AppleDouble Finder Info entry must be 32 bytes")

    return AppleDoubleFile(entries)
