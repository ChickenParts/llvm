# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj %t/input.s -o %t.o
# RUN: llvm-objcopy --dump-section .text=%t.bin %t.o
# RUN: %python %t/check.py %t.bin
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj %t/input.s -o %t.186.o
# RUN: llvm-objcopy --dump-section .text=%t.186.bin %t.186.o
# RUN: %python %t/check.py %t.186.bin
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj %t/input.s -o %t.286.o
# RUN: llvm-objcopy --dump-section .text=%t.286.bin %t.286.o
# RUN: %python %t/check.py %t.286.bin
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/input.s -o %t.obj
# RUN: llvm-objdump -s %t.obj | FileCheck %s --check-prefix=OMF
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj %t/input.s -o %t.386.o
# RUN: llvm-objdump -s %t.386.o | FileCheck %s --check-prefix=I386
#
# Long Jcc needs 386; earlier CPUs must invert a short Jcc over a near JMP.
# Assert full forward/backward displacements, not just successful assembly.
# OMF: 7503e9c8
# I386: 0f84c800
#--- input.s
.text
start:
 je target
 .space 200, 0x90
target:
 jne start
 retw
#--- check.py
import sys
from pathlib import Path
actual = Path(sys.argv[1]).read_bytes()
expected = bytes.fromhex('75 03 e9 c8 00') + b'\x90' * 200 + bytes.fromhex('74 03 e9 2e ff c3')
assert actual == expected, actual.hex()
