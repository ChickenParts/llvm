# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/only-bss.s -o %t/only-bss.o
# RUN: ld64.lld -arch m68k -r -o %t/only-bss.partial.o %t/only-bss.o
# RUN: llvm-readobj --sections --symbols %t/only-bss.partial.o | FileCheck %s --check-prefix=ONLY
# RUN: llvm-objdump --macho --private-headers %t/only-bss.partial.o | FileCheck %s --check-prefix=ONLY-LOAD
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/trailing.s -o %t/trailing.o
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/trailing.o
# RUN: llvm-readobj --sections --section-data --relocations --symbols %t/partial.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm --format=posix -n %t/partial.o | FileCheck %s --check-prefix=PARTIAL-NM
# RUN: llvm-objdump --macho --private-headers %t/partial.o | FileCheck %s --check-prefix=PARTIAL-LOAD
# RUN: ld64.lld -arch m68k -r -o %t/partial2.o %t/partial.o
# RUN: llvm-readobj --sections --section-data --relocations --symbols %t/partial2.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm --format=posix -n %t/partial2.o | FileCheck %s --check-prefix=PARTIAL-NM
# RUN: llvm-objdump --macho --private-headers %t/partial2.o | FileCheck %s --check-prefix=PARTIAL-LOAD
# RUN: ld64.lld -arch m68k -static -e _start -o %t/final %t/partial2.o
# RUN: llvm-readobj --sections --relocations --symbols %t/final | FileCheck %s --check-prefix=FINAL --implicit-check-not='GENERIC_RELOC_VANILLA'

# A fileless zero-fill section keeps its VM alignment and symbol offsets, but
# its alignment does not consume file bytes or move the section past a
# hypothetical file position. This also applies when BSS is the final or only
# section in an M68k NeXTSTEP MH_OBJECT file.
# ONLY: Name: __bss
# ONLY: Address: 0x0
# ONLY: Size: 0x20
# ONLY: Offset: 0
# ONLY: Alignment: 4
# ONLY: Type: ZeroFill (0x1)
# ONLY: Name: _only_zero
# ONLY: Value: 0x0
# ONLY-LOAD: cmd LC_SEGMENT
# ONLY-LOAD: vmsize 0x00000020
# ONLY-LOAD: fileoff 276
# ONLY-LOAD-NEXT: filesize 0
# PARTIAL: Name: __text
# PARTIAL: Address: 0x0
# PARTIAL: Name: __bss
# PARTIAL: Address: 0x10
# PARTIAL: Size: 0x20
# PARTIAL: Offset: 0
# PARTIAL: Alignment: 4
# PARTIAL: Type: ZeroFill (0x1)
# PARTIAL: Section __text {
# PARTIAL-NEXT: 0x0 0 2 0 GENERIC_RELOC_VANILLA 0 __bss
# PARTIAL-DAG: Name: _start
# PARTIAL-DAG: Name: _high_zero
# PARTIAL-DAG: Value: 0x10
# PARTIAL-NM-DAG: _high_zero b 10 0
# PARTIAL-LOAD: cmd LC_SEGMENT
# PARTIAL-LOAD: vmsize 0x00000030
# PARTIAL-LOAD: fileoff 276
# PARTIAL-LOAD-NEXT: filesize 6
# FINAL: Name: __bss
# FINAL: Size: 0x20
# FINAL: Type: ZeroFill (0x1)
# FINAL: Relocations [
# FINAL-NEXT: ]
# FINAL-DAG: Name: _high_zero

#--- only-bss.s
.zerofill __DATA,__bss,_only_zero,32,4

#--- trailing.s
.section __TEXT,__text,regular,pure_instructions
.globl _start
_start:
.long _high_zero
rts
.zerofill __DATA,__bss,_high_zero,32,4
