#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Disk Copy 4.2 image construction and structural verification."""

from __future__ import annotations

import dataclasses
import struct

try:
    from mac68k_common import PackError
except ImportError:  # Standalone development/testing fallback.
    class PackError(ValueError):
        pass

_HEADER_SIZE = 0x54
_MAGIC = 0x0100
_HEADER = struct.Struct(">64sIIIIBBH")

# Common floppy data-fork geometries. Tag data is intentionally omitted: HFS
# does not require it and Disk Copy 6-era readers accept tagless DC42 images.
_GEOMETRIES = {
    400 * 1024: (0x00, 0x02),  # 400K GCR, single-sided
    800 * 1024: (0x01, 0x22),  # 800K GCR, double-sided
    720 * 1024: (0x02, 0x22),  # 720K MFM, double-sided
    1440 * 1024: (0x03, 0x22),  # 1.44M MFM, double-sided
}


@dataclasses.dataclass(frozen=True)
class DiskCopy42Image:
    """One parsed tagless or tagged Disk Copy 4.2 image."""

    name: str
    data: bytes
    tags: bytes
    encoding: int
    format_byte: int


def _encode_name(name: str) -> bytes:
    if not isinstance(name, str):
        raise PackError("Disk Copy image name must be a string")
    if ":" in name or "\0" in name:
        raise PackError("Disk Copy image name contains a forbidden character")
    try:
        encoded = name.encode("mac_roman")
    except UnicodeEncodeError as error:
        raise PackError(
            f"Disk Copy image name is not representable in MacRoman: {name!r}"
        ) from error
    if not 1 <= len(encoded) <= 63:
        raise PackError("Disk Copy image name must contain 1..63 MacRoman bytes")
    return bytes((len(encoded),)) + encoded + bytes(63 - len(encoded))


def dc42_checksum(data: bytes, *, skip: int = 0) -> int:
    """Return the rotate-add checksum used by Disk Copy 4.2.

    The format checksums consecutive big-endian 16-bit words. Each word is
    added to the 32-bit accumulator and the result is then rotated right by one
    bit. Tag checksums conventionally skip the first 12 bytes.
    """

    if not 0 <= skip <= len(data):
        raise PackError("Disk Copy checksum skip is outside its input")
    payload = data[skip:]
    if len(payload) & 1:
        payload += b"\0"

    checksum = 0
    for (word,) in struct.iter_unpack(">H", payload):
        checksum = (checksum + word) & 0xFFFFFFFF
        checksum = ((checksum >> 1) | ((checksum & 1) << 31)) & 0xFFFFFFFF
    return checksum


def build_dc42(
    data: bytes,
    *,
    name: str,
    tags: bytes = b"",
    encoding: int | None = None,
    format_byte: int | None = None,
) -> bytes:
    """Wrap a raw floppy image in a deterministic Disk Copy 4.2 header."""

    geometry = _GEOMETRIES.get(len(data))
    if encoding is None or format_byte is None:
        if geometry is None:
            raise PackError(
                "Disk Copy output requires a recognized 400K, 720K, 800K, "
                "or 1.44M floppy geometry, or explicit encoding/format bytes"
            )
        default_encoding, default_format = geometry
        if encoding is None:
            encoding = default_encoding
        if format_byte is None:
            format_byte = default_format

    if not 0 <= encoding <= 0xFF:
        raise PackError("Disk Copy encoding does not fit in one byte")
    if not 0 <= format_byte <= 0xFF:
        raise PackError("Disk Copy format byte does not fit in one byte")
    if len(data) > 0xFFFFFFFF or len(tags) > 0xFFFFFFFF:
        raise PackError("Disk Copy section length does not fit in 32 bits")
    if tags and len(tags) % 12:
        raise PackError("Disk Copy tag data must contain whole 12-byte records")

    header = _HEADER.pack(
        _encode_name(name),
        len(data),
        len(tags),
        dc42_checksum(data),
        dc42_checksum(tags, skip=12 if tags else 0),
        encoding,
        format_byte,
        _MAGIC,
    )
    assert len(header) == _HEADER_SIZE
    return header + data + tags


def looks_like_dc42(blob: bytes) -> bool:
    """Return true when a byte stream has a plausible DC42 header."""

    return (
        len(blob) >= _HEADER_SIZE
        and 1 <= blob[0] <= 63
        and struct.unpack_from(">H", blob, 0x52)[0] == _MAGIC
    )


def parse_dc42(blob: bytes) -> DiskCopy42Image:
    """Parse and checksum a complete Disk Copy 4.2 image."""

    if len(blob) < _HEADER_SIZE:
        raise PackError("truncated Disk Copy 4.2 header")
    (
        raw_name,
        data_size,
        tag_size,
        data_checksum,
        tag_checksum,
        encoding,
        format_byte,
        magic,
    ) = _HEADER.unpack_from(blob)

    name_length = raw_name[0]
    if not 1 <= name_length <= 63:
        raise PackError("invalid Disk Copy image-name length")
    if magic != _MAGIC:
        raise PackError("invalid Disk Copy 4.2 private word")
    expected_size = _HEADER_SIZE + data_size + tag_size
    if len(blob) != expected_size:
        if len(blob) < expected_size:
            raise PackError("truncated Disk Copy image data")
        raise PackError("unexpected bytes after Disk Copy image data")
    if tag_size and tag_size % 12:
        raise PackError("Disk Copy tag data has a partial record")

    data = blob[_HEADER_SIZE : _HEADER_SIZE + data_size]
    tags = blob[_HEADER_SIZE + data_size :]
    if dc42_checksum(data) != data_checksum:
        raise PackError("Disk Copy data checksum mismatch")
    if dc42_checksum(tags, skip=12 if tags else 0) != tag_checksum:
        raise PackError("Disk Copy tag checksum mismatch")

    geometry = _GEOMETRIES.get(data_size)
    if geometry is not None and (encoding, format_byte) != geometry:
        raise PackError(
            "Disk Copy encoding/format bytes do not match the image geometry"
        )

    name_bytes = raw_name[1 : 1 + name_length]
    try:
        name = name_bytes.decode("mac_roman")
    except UnicodeDecodeError as error:  # mac_roman decodes all bytes, defensive.
        raise PackError("invalid Disk Copy image name") from error

    return DiskCopy42Image(name, data, tags, encoding, format_byte)
