#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import pathlib
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_common as common
import mac68k_formats as formats
import mac68k_resources as resources


class ResourceForkTests(unittest.TestCase):
    def test_round_trip_preserves_names_attributes_and_payloads(self) -> None:
        original = (
            formats.Resource(
                b"MENU", 128, b"menu-data", attributes=0x20, name=b"Apple"
            ),
            formats.Resource(
                b"STR#", 129, b"strings", attributes=0x04, name=b"Commands"
            ),
            formats.Resource(b"ICN#", -16455, b"icon-data"),
        )

        fork = formats.build_resource_fork(original)
        parsed = resources.parse_resource_fork(fork)

        self.assertEqual(
            parsed,
            tuple(
                sorted(
                    original,
                    key=lambda resource: (
                        resource.resource_type,
                        resource.resource_id,
                    ),
                )
            ),
        )

    def test_accepts_zeroed_resource_map_header_copy(self) -> None:
        fork = bytearray(
            formats.build_resource_fork(
                (formats.Resource(b"STR ", 128, b"hello"),)
            )
        )
        map_offset = int.from_bytes(fork[4:8], "big")
        fork[map_offset : map_offset + 16] = bytes(16)

        parsed = resources.parse_resource_fork(bytes(fork))

        self.assertEqual(parsed[0].resource_type, b"STR ")
        self.assertEqual(parsed[0].resource_id, 128)
        self.assertEqual(parsed[0].data, b"hello")

    def test_merge_keeps_generated_and_application_resources(self) -> None:
        generated = (
            formats.Resource(b"CODE", 0, b"jump-table"),
            formats.Resource(b"CODE", 1, b"program", attributes=0x60),
            formats.Resource(b"SIZE", -1, b"size"),
        )
        application = formats.build_resource_fork(
            (
                formats.Resource(b"MENU", 128, b"menu", name=b"File"),
                formats.Resource(b"STR#", 128, b"strings"),
            )
        )

        merged = resources.merge_resources(generated, (application,))
        keys = {
            (resource.resource_type, resource.resource_id) for resource in merged
        }

        self.assertEqual(
            keys,
            {
                (b"CODE", 0),
                (b"CODE", 1),
                (b"SIZE", -1),
                (b"MENU", 128),
                (b"STR#", 128),
            },
        )

    def test_merge_rejects_generated_resource_collision(self) -> None:
        generated = (formats.Resource(b"CODE", 1, b"program"),)
        application = formats.build_resource_fork(
            (formats.Resource(b"CODE", 1, b"replacement"),)
        )

        with self.assertRaisesRegex(common.PackError, "collides"):
            resources.merge_resources(generated, (application,))

    def test_merge_rejects_collision_between_resource_inputs(self) -> None:
        first = formats.build_resource_fork(
            (formats.Resource(b"MENU", 128, b"first"),)
        )
        second = formats.build_resource_fork(
            (formats.Resource(b"MENU", 128, b"second"),)
        )

        with self.assertRaisesRegex(common.PackError, "collides"):
            resources.merge_resources((), (first, second))

    def test_parser_rejects_reference_list_outside_map(self) -> None:
        fork = bytearray(
            formats.build_resource_fork(
                (formats.Resource(b"MENU", 128, b"menu"),)
            )
        )
        map_offset = int.from_bytes(fork[4:8], "big")
        type_offset = int.from_bytes(
            fork[map_offset + 24 : map_offset + 26], "big"
        )
        type_entry = map_offset + type_offset + 2
        fork[type_entry + 6 : type_entry + 8] = b"\xff\xff"

        with self.assertRaisesRegex(common.PackError, "reference list"):
            resources.parse_resource_fork(bytes(fork))

    def test_parser_rejects_resource_payload_outside_data_area(self) -> None:
        fork = bytearray(
            formats.build_resource_fork(
                (formats.Resource(b"MENU", 128, b"menu"),)
            )
        )
        data_length = int.from_bytes(fork[8:12], "big")
        map_offset = int.from_bytes(fork[4:8], "big")
        type_offset = int.from_bytes(
            fork[map_offset + 24 : map_offset + 26], "big"
        )
        type_entry = map_offset + type_offset + 2
        reference_offset = int.from_bytes(
            fork[type_entry + 6 : type_entry + 8], "big"
        )
        reference = map_offset + type_offset + reference_offset
        fork[reference + 4 : reference + 8] = data_length.to_bytes(4, "big")

        with self.assertRaisesRegex(common.PackError, "declared region"):
            resources.parse_resource_fork(bytes(fork))

    def test_parser_rejects_overlapping_data_and_map_regions(self) -> None:
        fork = bytearray(
            formats.build_resource_fork(
                (formats.Resource(b"MENU", 128, b"menu"),)
            )
        )
        data_offset = int.from_bytes(fork[0:4], "big")
        fork[4:8] = (data_offset + 1).to_bytes(4, "big")

        with self.assertRaisesRegex(common.PackError, "overlap"):
            resources.parse_resource_fork(bytes(fork))


if __name__ == "__main__":
    unittest.main()
