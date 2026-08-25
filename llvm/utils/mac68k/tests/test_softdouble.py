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
SOURCE = pathlib.Path(__file__).with_name("test_softdouble.c")
RUNTIME = ROOT / "softdouble.c"


def main() -> int:
    compiler = os.environ.get("CC") or shutil.which("clang") or shutil.which("cc")
    if compiler is None:
        print("SKIP: no host C compiler available")
        return 0

    with tempfile.TemporaryDirectory(prefix="mac68k-softdouble-") as directory:
        output = pathlib.Path(directory) / "test_softdouble"
        subprocess.run(
            [
                compiler,
                "-std=c11",
                "-O2",
                "-fno-builtin",
                "-Wall",
                "-Wextra",
                "-Werror",
                str(RUNTIME),
                str(SOURCE),
                "-o",
                str(output),
            ],
            check=True,
        )
        subprocess.run([str(output)], check=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
