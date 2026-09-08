# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/first.s -o %t.first.o
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/last.s -o %t.last.o
# RUN: ld.lld -m elf_ia16 -Ttext=0 %t.first.o %t.last.o -o %t.exe
# RUN: llvm-objcopy --dump-section .text=%t.bin %t.exe
# RUN: %python %t/check.py %t.bin
# RUN: ld.lld -m elf_ia16 -Ttext=0x11200 %t.first.o %t.last.o -o %t.nonzero
# RUN: llvm-objcopy --dump-section .text=%t.nonzero.bin %t.nonzero
# RUN: %python %t/check.py %t.nonzero.bin
# RUN: not ld.lld -m elf_ia16 -T %t/oversized.ld %t.first.o %t.last.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: ld.lld -m elf_i386 --image-base=0 -Ttext=0 %t.first.o %t.last.o -o %t.i386
# RUN: llvm-objcopy --dump-section .text=%t.i386.bin %t.i386
# RUN: %python %t/check.py %t.i386.bin
# RUN: not ld.lld -m elf_ia16 -T %t/separate.ld %t.first.o %t.last.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: not ld.lld -m elf_i386 --image-base=0 -T %t/separate.ld %t.first.o %t.last.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR
# ERR: relocation R_386_PC16 out of range
#
# IA-16 near calls wrap IP within one 64 KiB segment; their displacement is not
# limited to signed 32 KiB when both endpoints are provably in that segment.
# Preserve existing i386 modulo behavior; distant or oversized IA16 code
# segments must not gain unchecked truncation.
#--- first.s
.text
.globl _start
_start:
 callw target
 .space 0x8ffd
#--- last.s
.text
.globl target
target:
 callw _start
 retw
#--- oversized.ld
SECTIONS {
 .text 0 : {
  *(.text)
  . = 0x10001;
 }
}
#--- separate.ld
SECTIONS {
 .text 0 : { *first.o(.text) }
 .far 0x20000 : { *last.o(.text) }
}
#--- check.py
import sys
from pathlib import Path
b = Path(sys.argv[1]).read_bytes()
assert len(b) == 0x9004, len(b)
assert b[:3] == bytes.fromhex('e8 fd 8f'), b[:3].hex()
assert b[0x9000:] == bytes.fromhex('e8 fd 6f c3'), b[0x9000:].hex()
