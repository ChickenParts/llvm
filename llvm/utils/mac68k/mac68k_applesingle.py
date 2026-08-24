# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""AppleSingle version 2 serialization and structural parsing."""

from __future__ import annotations

import dataclasses
import datetime as _datetime
import struct
from collections.abc import Iterable

from mac68k_common import (
    PackError,
    _APPLESINGLE_DATA_FORK,
    _APPLESINGLE_EPOCH,
    _APPLESINGLE_FILE_DATES,
    _APPLESINGLE_FINDER_INFO,
    _APPLESINGLE_MAGIC,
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
class AppleSingleEntry:
    entry_id: int
    data: bytes

    def __post_init__(self) -> None:
        if not 1 <= self.entry_id <= 0xFFFFFFFF:
            raise PackError(f"invalid AppleSingle entry ID {self.entry_id}")
        if len(self.data) > 0xFFFFFFFF:
            raise PackError("AppleSingle entry length exceeds 32 bits")


@dataclasses.dataclass(frozen=True)
class AppleSingleFile:
    entries: dict[int, bytes]

    @property
    def resource_fork(self) -> bytes:
        try:
            return self.entries[_APPLESINGLE_RESOURCE_FORK]
        except KeyError as error:
            raise PackError("AppleSingle file has no resource fork entry") from error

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
        raise PackError("AppleSingle real name must be encodable as MacRoman") from error
    if not 1 <= len(encoded) <= 63:
        raise PackError("AppleSingle real name must contain 1 to 63 MacRoman bytes")
    return encoded


def _file_date(value: _datetime.datetime) -> int:
    if value.tzinfo is None:
        value = value.replace(tzinfo=_datetime.timezone.utc)
    seconds = int(
        (value.astimezone(_datetime.timezone.utc) - _APPLESINGLE_EPOCH).total_seconds()
    )
    if not -(1 << 31) <= seconds < (1 << 31):
        raise PackError("AppleSingle timestamp is outside the signed 32-bit range")
    return seconds


def _build_entries(
    resource_fork: bytes,
    *,
    name: str,
    file_type: str,
    creator: str,
    data_fork: bytes,
    finder_flags: int,
    created: _datetime.datetime | None,
    modified: _datetime.datetime | None,
) -> tuple[AppleSingleEntry, ...]:
    if len(resource_fork) > 0xFFFFFFFF or len(data_fork) > 0xFFFFFFFF:
        raise PackError("AppleSingle fork length exceeds 32 bits")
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

    # Keep frequently read metadata near the header. The data fork is last, as
    # recommended by the version 2 developer note, so it can grow cheaply.
    return (
        AppleSingleEntry(_APPLESINGLE_FINDER_INFO, finder_info),
        AppleSingleEntry(_APPLESINGLE_FILE_DATES, file_dates),
        AppleSingleEntry(_APPLESINGLE_REAL_NAME, _real_name(name)),
        AppleSingleEntry(_APPLESINGLE_RESOURCE_FORK, resource_fork),
        AppleSingleEntry(_APPLESINGLE_DATA_FORK, data_fork),
    )


def build_applesingle(
    resource_fork: bytes,
    *,
    name: str,
    file_type: str = "APPL",
    creator: str = "LLVM",
    data_fork: bytes = b"",
    finder_flags: int = 0,
    created: _datetime.datetime | None = None,
    modified: _datetime.datetime | None = None,
) -> bytes:
    """Build a deterministic AppleSingle version 2 file.

    Entry data is four-byte aligned. All five Macintosh entries are emitted,
    including an explicit zero-length data fork for resource-only applications.
    """

    entries = _build_entries(
        resource_fork,
        name=name,
        file_type=file_type,
        creator=creator,
        data_fork=data_fork,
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
            raise PackError("AppleSingle file length exceeds 32 bits")

    return (
        _HEADER.pack(
            _APPLESINGLE_MAGIC,
            _APPLESINGLE_VERSION,
            bytes(16),
            len(entries),
        )
        + descriptors
        + payload
    )


def _validate_nonoverlap(
    ranges: Iterable[tuple[int, int, int]], descriptor_end: int
) -> None:
    previous_end = descriptor_end
    for offset, length, entry_id in sorted(ranges):
        if offset < descriptor_end:
            raise PackError(
                f"AppleSingle entry {entry_id} overlaps the header or descriptors"
            )
        if length and offset < previous_end:
            raise PackError(f"overlapping AppleSingle entry {entry_id}")
        previous_end = max(previous_end, offset + length)


def parse_applesingle(data: bytes) -> AppleSingleFile:
    """Parse and structurally validate an AppleSingle version 2 file."""

    if len(data) < _HEADER.size:
        raise PackError("truncated AppleSingle header")
    magic, version, filler, entry_count = _HEADER.unpack_from(data)
    if magic != _APPLESINGLE_MAGIC:
        raise PackError(f"invalid AppleSingle magic 0x{magic:08x}")
    if version != _APPLESINGLE_VERSION:
        raise PackError(f"unsupported AppleSingle version 0x{version:08x}")
    if filler != bytes(16):
        raise PackError("AppleSingle filler is not zero")

    descriptor_end = _HEADER.size + entry_count * _DESCRIPTOR.size
    if descriptor_end > len(data):
        raise PackError("truncated AppleSingle entry descriptor table")

    entries: dict[int, bytes] = {}
    ranges: list[tuple[int, int, int]] = []
    for index in range(entry_count):
        descriptor_offset = _HEADER.size + index * _DESCRIPTOR.size
        entry_id, offset, length = _DESCRIPTOR.unpack_from(data, descriptor_offset)
        if entry_id == 0:
            raise PackError("AppleSingle entry ID 0 is invalid")
        if entry_id in entries:
            raise PackError(f"duplicate AppleSingle entry ID {entry_id}")
        if offset > len(data) or length > len(data) - offset:
            raise PackError(f"truncated AppleSingle entry {entry_id}")
        entries[entry_id] = data[offset : offset + length]
        ranges.append((offset, length, entry_id))

    _validate_nonoverlap(ranges, descriptor_end)

    dates = entries.get(_APPLESINGLE_FILE_DATES)
    if dates is not None and len(dates) != _FILE_DATES.size:
        raise PackError("AppleSingle File Dates entry must be 16 bytes")
    finder = entries.get(_APPLESINGLE_FINDER_INFO)
    if finder is not None and len(finder) != _FINDER_INFO.size:
        raise PackError("AppleSingle Finder Info entry must be 32 bytes")

    return AppleSingleFile(entries)
