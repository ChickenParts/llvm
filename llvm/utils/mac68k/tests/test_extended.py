#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import os
import pathlib
import shutil
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
SOURCE = pathlib.Path(__file__).with_name("test_extended.c")


def main() -> int:
    compiler = os.environ.get("CC") or shutil.which("clang") or shutil.which("cc")
    if compiler is None:
        print("SKIP: no host C compiler available")
        return 0

    with tempfile.TemporaryDirectory(prefix="mac68k-extended-") as directory:
        output = pathlib.Path(directory) / "test_extended"
        subprocess.run(
            [
                compiler,
                "-std=c11",
                "-O0",
                "-fno-builtin",
                "-Wall",
                "-Wextra",
                "-Werror",
                "-I",
                str(ROOT),
                "-iquote",
                str(ROOT / "include"),
                str(SOURCE),
                "-lm",
                "-o",
                str(output),
            ],
            check=True,
        )
        subprocess.run([str(output)], check=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
