#!/usr/bin/env python3
"""Expose the numeric 80586 alias through Clang's IA-16 frontend."""
from __future__ import annotations

from pathlib import Path


def replace_once(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    count = text.count(old)
    if count != 1:
        raise RuntimeError(
            f"{path}: expected exactly one replacement site, found {count}"
        )
    path.write_text(text.replace(old, new), encoding="utf-8")


def main() -> None:
    target = Path("clang/lib/Basic/Targets/X86.cpp")
    replace_once(
        target,
        '''      .Case("80386", true)
      .Case("80486", true)
      .Default(false);''',
        '''      .Case("80386", true)
      .Case("80486", true)
      .Case("80586", true)
      .Default(false);''',
    )
    replace_once(
        target,
        '''  Values.append({"8086", "80186", "80286", "v20", "v30", "80386", "80486"});''',
        '''  Values.append({"8086", "80186", "80286", "v20", "v30", "80386",
                 "80486", "80586"});''',
    )

    test = Path("clang/test/Driver/ia16-numeric-cpu-aliases.c")
    replace_once(
        test,
        '''// RUN: %clang -target ia16-none-elf -mcpu=80386 -c %s -o %t.386.o
// RUN: %clang -target ia16-none-elf -mcpu=80486 -c %s -o %t.486.o

unsigned short identity(unsigned short value) { return value; }
''',
        '''// RUN: %clang -target ia16-none-elf -mcpu=80386 -c %s -o %t.386.o
// RUN: %clang -target ia16-none-elf -mcpu=80486 -c %s -o %t.486.o
// RUN: %clang -target ia16-none-elf -mcpu=80586 -c %s -o %t.586.o
// RUN: %clang -target ia16-none-elf -mcpu=80586 -E -dM %s \\
// RUN:   | FileCheck %s --check-prefix=I586

// I586-DAG: #define __i586__ 1
// I586-DAG: #define __pentium__ 1

unsigned short identity(unsigned short value) { return value; }
''',
    )

    source = target.read_text(encoding="utf-8")
    regression = test.read_text(encoding="utf-8")
    if '.Case("80586", true)' not in source:
        raise RuntimeError("80586 is still absent from IA16TargetInfo validation")
    if '"80486", "80586"' not in source:
        raise RuntimeError("80586 is still absent from the advertised CPU list")
    for expected in ("-mcpu=80586", "__i586__", "__pentium__"):
        if expected not in regression:
            raise RuntimeError(f"missing regression marker: {expected}")


if __name__ == "__main__":
    main()
