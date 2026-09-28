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
# RUN: ld.lld -m elf_ia16 -T %t/rom.ld %t.first.o %t.last.o -o %t.rom
# RUN: od -An -tx1 -N3 %t.rom | FileCheck %s --check-prefix=ROM-HEADER
# RUN: od -An -tx1 -j 3 -N3 %t.rom | FileCheck %s --check-prefix=ROM-FORWARD
# RUN: od -An -tx1 -j 36867 -N4 %t.rom | FileCheck %s --check-prefix=ROM-BACKWARD
# RUN: ld.lld -m elf_ia16 -T %t/rom-nonzero-origin.ld %t.first.o %t.last.o -o %t.rom-nonzero-origin
# RUN: llvm-objcopy --dump-section .text=%t.rom-nonzero-origin.text %t.rom-nonzero-origin
# RUN: od -An -tx1 -N3 %t.rom-nonzero-origin.text | FileCheck %s --check-prefix=ROM-FORWARD
# RUN: od -An -tx1 -j 36864 -N4 %t.rom-nonzero-origin.text | FileCheck %s --check-prefix=ROM-BACKWARD
# RUN: ld.lld -m elf_ia16 -T %t/rom-end-at-limit.ld %t.first.o %t.last.o -o %t.rom-end-at-limit
# RUN: wc -c < %t.rom-end-at-limit | FileCheck %s --check-prefix=ROM-END
# RUN: not ld.lld -m elf_ia16 -T %t/oversized.ld %t.first.o %t.last.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: not ld.lld -m elf_ia16 -T %t/rom-crosses-segment.ld %t.first.o %t.last.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: not ld.lld -m elf_ia16 -T %t/rom-no-aligned-origin.ld %t.first.o %t.last.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: ld.lld -m elf_i386 --image-base=0 -Ttext=0 %t.first.o %t.last.o -o %t.i386
# RUN: llvm-objcopy --dump-section .text=%t.i386.bin %t.i386
# RUN: %python %t/check.py %t.i386.bin
# RUN: not ld.lld -m elf_ia16 -T %t/separate.ld %t.first.o %t.last.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR
# RUN: not ld.lld -m elf_i386 --image-base=0 -T %t/separate.ld %t.first.o %t.last.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR
# ROM-HEADER: 55 aa 00
# ROM-FORWARD: e8 fd 8f
# ROM-BACKWARD: e8 fd 6f c3
# ROM-END: 65536
# ERR: relocation R_386_PC16 out of range
#
# A non-paragraph-aligned .text VMA is accepted only when an allocated image
# section establishes the paragraph-aligned origin. Without that evidence,
# the linker keeps the signed-range check.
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
#--- rom.ld
OUTPUT_FORMAT(binary)
SECTIONS {
 .header 0 : { BYTE(0x55) BYTE(0xaa) BYTE(0) }
 .text 3 : SUBALIGN(1) { *(.text*) }
}
#--- rom-nonzero-origin.ld
SECTIONS {
 .header 0x11200 : { BYTE(0x55) BYTE(0xaa) BYTE(0) }
 .text 0x11203 : SUBALIGN(1) { *(.text*) }
}
#--- rom-end-at-limit.ld
OUTPUT_FORMAT(binary)
SECTIONS {
 .header 0 : { BYTE(0x55) BYTE(0xaa) BYTE(0) }
 .text 3 : SUBALIGN(1) {
  *(.text*)
  . = 0x10000;
 }
}
#--- rom-crosses-segment.ld
OUTPUT_FORMAT(binary)
SECTIONS {
 .header 0 : { BYTE(0x55) BYTE(0xaa) BYTE(0) }
 .text 3 : SUBALIGN(1) {
  *(.text*)
  . = 0x10002;
 }
}
#--- rom-no-aligned-origin.ld
SECTIONS {
 .text 3 : SUBALIGN(1) { *(.text*) }
}
#--- check.py
import sys
from pathlib import Path
b = Path(sys.argv[1]).read_bytes()
assert len(b) == 0x9004, len(b)
assert b[:3] == bytes.fromhex('e8 fd 8f'), b[:3].hex()
assert b[0x9000:] == bytes.fromhex('e8 fd 6f c3'), b[0x9000:].hex()
