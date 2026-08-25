#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import pathlib
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_binhex as binhex
from mac68k_common import PackError


class BinHexTests(unittest.TestCase):
    def test_crc_matches_ccitt_xmodem_vector(self) -> None:
        self.assertEqual(binhex.binhex_crc(b"123456789"), 0x31C3)

    def test_rfc_rle_examples(self) -> None:
        unchanged = bytes.fromhex("00 11 22 33 44 55 66 77")
        repeated = bytes.fromhex("11 22 22 22 22 22 22 33")
        marker = bytes.fromhex("11 22 90 33 44")
        self.assertEqual(binhex.rle_encode(unchanged), unchanged)
        self.assertEqual(
            binhex.rle_encode(repeated), bytes.fromhex("11 22 90 06 33")
        )
        self.assertEqual(
            binhex.rle_encode(marker), bytes.fromhex("11 22 90 00 33 44")
        )
        self.assertEqual(binhex.rle_encode(b"\x90" * 3), b"\x90\0" * 3)

    def test_rle_round_trip_boundary_runs(self) -> None:
        payload = b"".join(
            bytes((value,)) * count
            for value, count in (
                (0x11, 1),
                (0x22, 2),
                (0x33, 3),
                (0x44, 254),
                (0x55, 255),
                (0x66, 256),
                (0x77, 300),
                (0x90, 1),
                (0x90, 2),
                (0x90, 3),
                (0x90, 144),
                (0x90, 300),
            )
        )
        encoded = binhex.rle_encode(payload)
        self.assertEqual(
            binhex.rle_decode(encoded, max_output_size=len(payload)), payload
        )
        with self.assertRaisesRegex(PackError, "size limit"):
            binhex.rle_decode(encoded, max_output_size=len(payload) - 1)

    def test_hqx_round_trip_all_tail_lengths(self) -> None:
        for size in range(260):
            with self.subTest(size=size):
                payload = bytes((index * 37 + 11) & 0xFF for index in range(size))
                encoded = binhex.hqx_encode(payload)
                self.assertEqual(binhex.hqx_decode(encoded), payload)
                wrapped = b" \r\n\t".join(
                    encoded[index : index + 7]
                    for index in range(0, len(encoded), 7)
                )
                self.assertEqual(binhex.hqx_decode(wrapped), payload)
        with self.assertRaisesRegex(PackError, "HQX data exceeds"):
            binhex.hqx_decode(binhex.hqx_encode(b"four"), max_output_size=3)

    def test_build_parse_round_trip_and_classic_lines(self) -> None:
        resource = b"resource" + b"\0" * 40 + b"\x90" * 144 + bytes(range(256))
        data = b"data fork\r" + b"A" * 300
        output = binhex.build_binhex(
            resource,
            name="Résumé",
            creator="LLVM",
            file_type="APPL",
            finder_flags=0xFFFF,
            data_fork=data,
        )
        self.assertEqual(
            output,
            binhex.build_binhex(
                resource,
                name="Résumé",
                creator="LLVM",
                file_type="APPL",
                finder_flags=0xFFFF,
                data_fork=data,
            ),
        )
        self.assertTrue(output.startswith(binhex._BINHEX_PREAMBLE + b"\r\r:"))
        self.assertNotIn(b"\n", output)
        self.assertTrue(all(len(line) <= 64 for line in output.split(b"\r")))
        self.assertTrue(binhex.looks_like_binhex(output))

        parsed = binhex.parse_binhex(output)
        self.assertEqual(parsed.name, "Résumé")
        self.assertEqual(parsed.file_type, "APPL")
        self.assertEqual(parsed.creator, "LLVM")
        self.assertEqual(parsed.finder_flags, 0xF800)
        self.assertEqual(parsed.data_fork, data)
        self.assertEqual(parsed.resource_fork, resource)

    def test_decoder_accepts_lf_and_text_before_preamble(self) -> None:
        output = binhex.build_binhex(
            b"fork", name="Hello", creator="LLVM", newline=b"\n"
        )
        decorated = b"Mail gateway note\r\n" + output
        self.assertEqual(binhex.parse_binhex(decorated).resource_fork, b"fork")

    def test_each_crc_is_checked(self) -> None:
        output = binhex.build_binhex(
            b"resource", name="Hello", creator="LLVM", data_fork=b"data"
        )
        compressed = binhex.hqx_decode(binhex._extract_hqx_payload(output))
        raw = bytearray(
            binhex.rle_decode(compressed, max_output_size=1024 * 1024)
        )
        name_length = raw[0]
        header_end = 1 + name_length + 1 + binhex._BINHEX_HEADER_TAIL.size
        _type, _creator, _flags, data_length, resource_length = (
            binhex._BINHEX_HEADER_TAIL.unpack_from(raw, 1 + name_length + 1)
        )
        data_offset = header_end + 2
        resource_offset = data_offset + data_length + 2
        self.assertEqual(resource_length, len(b"resource"))

        for offset, message in (
            (1, "header CRC"),
            (data_offset, "data-fork CRC"),
            (resource_offset, "resource-fork CRC"),
        ):
            with self.subTest(message=message):
                corrupted = bytearray(raw)
                corrupted[offset] ^= 1
                armored = (
                    binhex._BINHEX_PREAMBLE
                    + b"\r\r:"
                    + binhex.hqx_encode(binhex.rle_encode(bytes(corrupted)))
                    + b":\r"
                )
                with self.assertRaisesRegex(PackError, message):
                    binhex.parse_binhex(armored)

    def test_rejects_malformed_envelopes(self) -> None:
        cases = (
            (b"nothing here", "start marker"),
            (binhex._BINHEX_PREAMBLE + b"\r\r:abc", "end marker"),
            (binhex._BINHEX_PREAMBLE + b"\r\r:~:", "HQX character"),
            (binhex._BINHEX_PREAMBLE + b"\r\r:!:", "quantum"),
        )
        for payload, message in cases:
            with self.subTest(message=message):
                with self.assertRaisesRegex(PackError, message):
                    binhex.parse_binhex(payload)

        with self.assertRaisesRegex(PackError, "RLE marker"):
            binhex.rle_decode(b"\x90", max_output_size=100)
        with self.assertRaisesRegex(PackError, "begins with"):
            binhex.rle_decode(b"\x90\x03", max_output_size=100)

    def test_rejects_invalid_metadata_and_fork_limits(self) -> None:
        for name in ("", "x" * 64, "bad:name", "bad\0name", "🙂"):
            with self.subTest(name=name):
                with self.assertRaises(PackError):
                    binhex.build_binhex(b"", name=name, creator="LLVM")
        with self.assertRaisesRegex(PackError, "creator"):
            binhex.build_binhex(b"", name="Hello", creator="BAD")

        output = binhex.build_binhex(
            b"resource", name="Hello", creator="LLVM", data_fork=b"data"
        )
        with self.assertRaisesRegex(PackError, "fork exceeds"):
            binhex.parse_binhex(output, max_fork_size=3)


if __name__ == "__main__":
    unittest.main()
