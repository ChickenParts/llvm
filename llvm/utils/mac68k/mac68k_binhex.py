#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

"""Bounds-checked BinHex 4.0 encoder and decoder for classic Mac files."""

from __future__ import annotations

import binascii
import dataclasses
import struct

from mac68k_common import PackError

_BINHEX_PREAMBLE = b"(This file must be converted with BinHex 4.0)"
_HQX_ALPHABET = (
    b"!\"#$%&'()*+,-012345689@ABCDEFGHIJKLMNPQRSTUVXYZ[`abcdefhijklmpqr"
)
_HQX_VALUES = {character: value for value, character in enumerate(_HQX_ALPHABET)}
_RLE_MARKER = 0x90
_BINHEX_HEADER_TAIL = struct.Struct(">4s4sHII")
_U16 = struct.Struct(">H")
_DEFAULT_MAX_FORK_SIZE = 512 * 1024 * 1024


@dataclasses.dataclass(frozen=True)
class BinHexFile:
    """One decoded BinHex 4.0 Macintosh file."""

    name: str
    file_type: str
    creator: str
    finder_flags: int
    data_fork: bytes
    resource_fork: bytes


def _encode_name(name: str) -> bytes:
    if not isinstance(name, str):
        raise PackError("BinHex filename must be a string")
    if ":" in name or "\0" in name:
        raise PackError("BinHex filename contains a forbidden classic Mac character")
    try:
        encoded = name.encode("mac_roman")
    except UnicodeEncodeError as error:
        raise PackError(
            f"BinHex filename is not representable in MacRoman: {name!r}"
        ) from error
    if not 1 <= len(encoded) <= 63:
        raise PackError("BinHex filename must contain 1..63 MacRoman bytes")
    return encoded


def _encode_fourcc(value: str, description: str) -> bytes:
    if not isinstance(value, str):
        raise PackError(f"BinHex {description} must be a string")
    try:
        encoded = value.encode("mac_roman")
    except UnicodeEncodeError as error:
        raise PackError(
            f"BinHex {description} is not representable in MacRoman: {value!r}"
        ) from error
    if len(encoded) != 4:
        raise PackError(f"BinHex {description} must contain exactly four bytes")
    return encoded


def binhex_crc(data: bytes) -> int:
    """Return the BinHex CRC-16/CCITT value for one protected region."""

    return binascii.crc_hqx(data, 0) & 0xFFFF


def hqx_encode(data: bytes) -> bytes:
    """Encode bytes with the BinHex 64-character, MSB-first alphabet."""

    output = bytearray()
    accumulator = 0
    bits = 0
    for byte in data:
        accumulator = (accumulator << 8) | byte
        bits += 8
        while bits >= 6:
            bits -= 6
            output.append(_HQX_ALPHABET[(accumulator >> bits) & 0x3F])
            if bits:
                accumulator &= (1 << bits) - 1
            else:
                accumulator = 0
    if bits:
        output.append(_HQX_ALPHABET[(accumulator << (6 - bits)) & 0x3F])
    return bytes(output)


def hqx_decode(data: bytes, *, max_output_size: int | None = None) -> bytes:
    """Decode one HQX payload with optional output-size enforcement."""

    if max_output_size is not None:
        if not isinstance(max_output_size, int) or isinstance(
            max_output_size, bool
        ):
            raise PackError("BinHex HQX size limit must be an integer")
        if max_output_size < 0:
            raise PackError("BinHex HQX size limit is negative")

    output = bytearray()
    accumulator = 0
    bits = 0
    digit_count = 0
    for character in data:
        if character in b" \t\r\n":
            continue
        value = _HQX_VALUES.get(character)
        if value is None:
            if 0x20 <= character <= 0x7E:
                rendered = repr(chr(character))
            else:
                rendered = f"0x{character:02x}"
            raise PackError(f"invalid BinHex HQX character {rendered}")
        digit_count += 1
        accumulator = (accumulator << 6) | value
        bits += 6
        while bits >= 8:
            bits -= 8
            if max_output_size is not None and len(output) == max_output_size:
                raise PackError(
                    "BinHex HQX data exceeds the configured size limit"
                )
            output.append((accumulator >> bits) & 0xFF)
            if bits:
                accumulator &= (1 << bits) - 1
            else:
                accumulator = 0

    if digit_count % 4 == 1:
        raise PackError("truncated BinHex HQX quantum")
    if bits and accumulator:
        raise PackError("non-zero BinHex HQX padding bits")
    return bytes(output)


def rle_encode(data: bytes) -> bytes:
    """Apply BinHex RLE90 compression using canonical run encodings."""

    output = bytearray()
    index = 0
    while index < len(data):
        byte = data[index]
        end = index + 1
        while end < len(data) and data[end] == byte:
            end += 1
        remaining = end - index

        # Escape every literal marker separately. This follows established
        # BinHex encoders and avoids ambiguity around a repeated 0x90 byte.
        if byte == _RLE_MARKER:
            output.extend((_RLE_MARKER, 0) * remaining)
            index = end
            continue

        # Begin each long chunk with a literal byte. A repeat count includes
        # that literal, so the decoder appends count - 1 additional bytes.
        while remaining:
            count = min(remaining, 255)
            if count <= 3:
                output.extend((byte,) * count)
            else:
                output.extend((byte, _RLE_MARKER, count))
            remaining -= count
        index = end
    return bytes(output)


def rle_decode(data: bytes, *, max_output_size: int) -> bytes:
    """Decode BinHex RLE90 with an explicit decompression-size bound."""

    if max_output_size < 0:
        raise PackError("BinHex decompression limit is negative")

    output = bytearray()
    previous: int | None = None
    index = 0
    while index < len(data):
        byte = data[index]
        index += 1
        if byte != _RLE_MARKER:
            if len(output) == max_output_size:
                raise PackError("BinHex RLE data exceeds the configured size limit")
            output.append(byte)
            previous = byte
            continue

        if index == len(data):
            raise PackError("truncated BinHex RLE marker")
        count = data[index]
        index += 1
        if count == 0:
            if len(output) == max_output_size:
                raise PackError("BinHex RLE data exceeds the configured size limit")
            output.append(_RLE_MARKER)
            previous = _RLE_MARKER
            continue
        if previous is None:
            raise PackError("BinHex RLE stream begins with a repeat marker")

        repeated = count - 1
        if repeated > max_output_size - len(output):
            raise PackError("BinHex RLE data exceeds the configured size limit")
        output.extend(bytes((previous,)) * repeated)
    return bytes(output)


def _build_binary_stream(
    resource_fork: bytes,
    *,
    name: str,
    creator: str,
    file_type: str,
    finder_flags: int,
    data_fork: bytes,
) -> bytes:
    name_bytes = _encode_name(name)
    type_bytes = _encode_fourcc(file_type, "file type")
    creator_bytes = _encode_fourcc(creator, "creator")
    if not isinstance(finder_flags, int) or isinstance(finder_flags, bool):
        raise PackError("BinHex Finder flags must be an integer")
    if not 0 <= finder_flags <= 0xFFFF:
        raise PackError("BinHex Finder flags do not fit in 16 bits")
    if len(data_fork) > 0xFFFFFFFF or len(resource_fork) > 0xFFFFFFFF:
        raise PackError("BinHex fork length does not fit in 32 bits")

    # BinHex carries only the high Finder flag bits.
    encoded_flags = finder_flags & 0xF800
    header = (
        bytes((len(name_bytes),))
        + name_bytes
        + b"\0"
        + _BINHEX_HEADER_TAIL.pack(
            type_bytes,
            creator_bytes,
            encoded_flags,
            len(data_fork),
            len(resource_fork),
        )
    )
    return (
        header
        + _U16.pack(binhex_crc(header))
        + data_fork
        + _U16.pack(binhex_crc(data_fork))
        + resource_fork
        + _U16.pack(binhex_crc(resource_fork))
    )


def build_binhex(
    resource_fork: bytes,
    *,
    name: str,
    creator: str,
    file_type: str = "APPL",
    finder_flags: int = 0,
    data_fork: bytes = b"",
    newline: bytes = b"\r",
) -> bytes:
    """Build a deterministic BinHex 4.0 text container."""

    if newline not in (b"\r", b"\n", b"\r\n"):
        raise PackError("BinHex newline must be CR, LF, or CRLF")
    binary = _build_binary_stream(
        resource_fork,
        name=name,
        creator=creator,
        file_type=file_type,
        finder_flags=finder_flags,
        data_fork=data_fork,
    )
    armored = b":" + hqx_encode(rle_encode(binary)) + b":"
    lines = [armored[offset : offset + 64] for offset in range(0, len(armored), 64)]
    return _BINHEX_PREAMBLE + newline + newline + newline.join(lines) + newline


def looks_like_binhex(data: bytes) -> bool:
    """Return true for the standard BinHex preamble near the start of a file."""

    return _BINHEX_PREAMBLE in data[:4096]


def _extract_hqx_payload(data: bytes) -> bytes:
    preamble = data.find(_BINHEX_PREAMBLE)
    start_at = preamble + len(_BINHEX_PREAMBLE) if preamble >= 0 else 0
    start = data.find(b":", start_at)
    if start < 0:
        raise PackError("no BinHex HQX start marker found")
    end = data.find(b":", start + 1)
    if end < 0:
        raise PackError("no BinHex HQX end marker found")
    if any(character not in b" \t\r\n" for character in data[end + 1 :]):
        raise PackError("unexpected bytes after BinHex HQX end marker")
    return data[start + 1 : end]


def parse_binhex(
    data: bytes,
    *,
    max_fork_size: int = _DEFAULT_MAX_FORK_SIZE,
) -> BinHexFile:
    """Parse and CRC-check a complete BinHex 4.0 file."""

    if not isinstance(max_fork_size, int) or isinstance(max_fork_size, bool):
        raise PackError("BinHex fork-size limit must be an integer")
    if max_fork_size < 0:
        raise PackError("BinHex fork-size limit is negative")

    maximum_binary_size = 1 + 63 + 1 + _BINHEX_HEADER_TAIL.size + 2
    maximum_binary_size += 2 * max_fork_size + 4
    compressed = hqx_decode(
        _extract_hqx_payload(data),
        max_output_size=2 * maximum_binary_size,
    )
    binary = rle_decode(compressed, max_output_size=maximum_binary_size)

    if not binary:
        raise PackError("empty BinHex binary stream")
    name_length = binary[0]
    if not 1 <= name_length <= 63:
        raise PackError("invalid BinHex filename length")
    header_end = 1 + name_length + 1 + _BINHEX_HEADER_TAIL.size
    if len(binary) < header_end + 2:
        raise PackError("truncated BinHex header")

    name_bytes = binary[1 : 1 + name_length]
    version_offset = 1 + name_length
    version = binary[version_offset]
    if version != 0:
        raise PackError(f"unsupported BinHex version {version}")

    type_bytes, creator_bytes, finder_flags, data_length, resource_length = (
        _BINHEX_HEADER_TAIL.unpack_from(binary, version_offset + 1)
    )
    if data_length > max_fork_size or resource_length > max_fork_size:
        raise PackError("BinHex fork exceeds the configured size limit")

    expected_size = header_end + 2 + data_length + 2 + resource_length + 2
    if len(binary) != expected_size:
        if len(binary) < expected_size:
            raise PackError("truncated BinHex fork data")
        raise PackError("unexpected bytes after BinHex resource fork")

    header = binary[:header_end]
    header_crc = _U16.unpack_from(binary, header_end)[0]
    if header_crc != binhex_crc(header):
        raise PackError("BinHex header CRC mismatch")

    data_offset = header_end + 2
    data_fork = binary[data_offset : data_offset + data_length]
    data_crc_offset = data_offset + data_length
    data_crc = _U16.unpack_from(binary, data_crc_offset)[0]
    if data_crc != binhex_crc(data_fork):
        raise PackError("BinHex data-fork CRC mismatch")

    resource_offset = data_crc_offset + 2
    resource_fork = binary[resource_offset : resource_offset + resource_length]
    resource_crc = _U16.unpack_from(binary, resource_offset + resource_length)[0]
    if resource_crc != binhex_crc(resource_fork):
        raise PackError("BinHex resource-fork CRC mismatch")

    return BinHexFile(
        name=name_bytes.decode("mac_roman"),
        file_type=type_bytes.decode("mac_roman"),
        creator=creator_bytes.decode("mac_roman"),
        finder_flags=finder_flags,
        data_fork=data_fork,
        resource_fork=resource_fork,
    )
