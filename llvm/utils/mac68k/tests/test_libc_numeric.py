#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

from __future__ import annotations

import json
import pathlib
import re
import unittest

REPO = pathlib.Path(__file__).resolve().parents[4]
CONFIG = REPO / "libc" / "config" / "classic"
STDLIB_CMAKE = REPO / "libc" / "src" / "stdlib" / "CMakeLists.txt"
ERRNO_HEADER = REPO / "libc" / "src" / "__support" / "libc_errno.h"
ERRNO_SOURCE = REPO / "libc" / "src" / "errno" / "libc_errno.cpp"

INTEGER_CONVERSIONS = (
    "atoi",
    "atol",
    "atoll",
    "strtol",
    "strtoll",
    "strtoul",
    "strtoull",
)


class ClassicMacNumericLibcTests(unittest.TestCase):
    def test_single_process_errno_uses_shared_storage(self) -> None:
        config = json.loads((CONFIG / "config.json").read_text(encoding="utf-8"))
        self.assertEqual(
            config["threads"]["LIBC_CONF_THREAD_MODE"]["value"],
            "LIBC_THREAD_MODE_SINGLE",
        )
        self.assertEqual(
            config["errno"]["LIBC_CONF_ERRNO_MODE"]["value"],
            "LIBC_ERRNO_MODE_SHARED",
        )

        header = ERRNO_HEADER.read_text(encoding="utf-8")
        source = ERRNO_SOURCE.read_text(encoding="utf-8")
        self.assertIn("#define LIBC_ERRNO_MODE_SHARED 3", header)
        self.assertIn("LIBC_ERRNO_MODE == LIBC_ERRNO_MODE_SHARED", source)
        self.assertIn('extern "C" int *__llvm_libc_errno()', source)

    def test_errno_header_and_integer_conversion_entrypoints_are_selected(self) -> None:
        headers = (CONFIG / "m68k" / "headers.txt").read_text(encoding="utf-8")
        entrypoints = (CONFIG / "m68k" / "entrypoints.txt").read_text(
            encoding="utf-8"
        )

        self.assertIn("libc.include.errno", headers)
        self.assertIn("libc.src.errno.errno", entrypoints)
        for name in INTEGER_CONVERSIONS:
            self.assertIn(f"libc.src.stdlib.{name}", entrypoints)

    def test_selected_conversions_are_backed_by_errno_aware_implementations(self) -> None:
        cmake = STDLIB_CMAKE.read_text(encoding="utf-8")
        for name in INTEGER_CONVERSIONS:
            block = re.search(
                rf"add_entrypoint_object\(\s*{name}\b(?P<body>.*?)\n\)",
                cmake,
                re.DOTALL,
            )
            self.assertIsNotNone(block, name)
            assert block is not None
            self.assertIn("libc.src.errno.errno", block.group("body"), name)
            self.assertIn("libc.src.__support.str_to_integer", block.group("body"), name)


if __name__ == "__main__":
    unittest.main()
