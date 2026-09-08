# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -filetype=obj -triple=ia16-pc-msdos-omf %t/ref.s -o %t/ref.obj
# RUN: llvm-mc -filetype=obj -triple=ia16-pc-msdos-omf %t/def.s -o %t/def.obj
# RUN: llvm-objdump --private-headers --reloc %t/ref.obj \
# RUN:   | FileCheck %s --check-prefix=OMF
# RUN: ld.lld -m elf_ia16 -T %t/layout.ld -e _start \
# RUN:   %t/ref.obj %t/def.obj -o %t/output
# RUN: llvm-readobj --file-headers %t/output | FileCheck %s --check-prefix=HDR
# RUN: llvm-objcopy --dump-section .text=%t/text.bin \
# RUN:   --dump-section .data=%t/data.bin %t/output
# RUN: %python %t/check.py %t/text.bin %t/data.bin

# OMF: file format omf-i86
# OMF: RELOCATION RECORDS
# OMF-DAG: OFFSET16
# OMF-DAG: extfunc
# OMF-DAG: extdata
# HDR: Machine: EM_386

#--- ref.s
.section .text,"ax",@progbits
.globl _start
_start:
  callw extfunc
  retw

.section .data,"aw",@progbits
.globl refs
refs:
  .word extdata
  .word 0xbeef

#--- def.s
.section .text,"ax",@progbits
.globl extfunc
extfunc:
  retw

.section .data,"aw",@progbits
.globl extdata
extdata:
  .word 0x1234

#--- layout.ld
SECTIONS {
  . = 0x1000;
  .text : { *(.text) }
  . = 0x2000;
  .data : { *(.data) }
}

#--- check.py
import sys
from pathlib import Path

text = Path(sys.argv[1]).read_bytes()
data = Path(sys.argv[2]).read_bytes()

# ref.o precedes def.o. extfunc is one byte after the return address of the
# three-byte CALL, and extdata follows the four-byte reference data block.
assert text == bytes.fromhex("e8 01 00 c3 c3"), text.hex(" ")
assert data == bytes.fromhex("04 20 ef be 34 12"), data.hex(" ")
