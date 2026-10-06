# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/preload.s -o %t/preload.o
# RUN: ld64.lld -arch m68k -static -preload -segalign 0x10 -segaddr __TEXT 0x10000 %t/preload.o -o %t/default
# RUN: ruby %S/Inputs/check-nextstep-preload.rb %t/default 0x10000 0x10000
# RUN: llvm-objdump --macho --all-headers %t/default | FileCheck %s --check-prefix=PRELOAD
# RUN: llvm-nm -m -g %t/default | FileCheck %s --check-prefix=PRELOAD-NM
# RUN: ld64.lld -arch m68k -static -preload -headerpad 0 -seg1addr 0x10000 %t/preload.o -o %t/default-alignment
# RUN: ruby %S/Inputs/check-nextstep-preload.rb %t/default-alignment 0x10000 0x10000 headers
# RUN: ld64.lld -arch m68k -static -preload -segalign 0x10 -segaddr __TEXT 0x10000 -e _other %t/preload.o -o %t/explicit
# RUN: ruby %S/Inputs/check-nextstep-preload.rb %t/explicit 0x10000 0x1000c
# RUN: not ld64.lld -arch m68k -static -preload -segalign 0x18 -segaddr __TEXT 0x10000 %t/preload.o -o %t/bad-align 2>&1 | FileCheck %s --check-prefix=BAD-ALIGN
# RUN: not ld64.lld -arch m68k -static -preload -segalign nope -segaddr __TEXT 0x10000 %t/preload.o -o %t/bad-align-hex 2>&1 | FileCheck %s --check-prefix=BAD-ALIGN-HEX
# RUN: not ld64.lld -arch m68k -static -preload -segalign 0x10 -segaddr __TEXT 0x10001 %t/preload.o -o %t/bad-address 2>&1 | FileCheck %s --check-prefix=BAD-ADDRESS
# RUN: not ld64.lld -arch m68k -static -preload -segalign 0x10 -segaddr __TEXT 0x10000 -segaddr __TEXT 0x10010 %t/preload.o -o %t/duplicate 2>&1 | FileCheck %s --check-prefix=DUPLICATE
# RUN: not ld64.lld -arch m68k -static -preload -segalign 0x10 -seg1addr 0x10000 -segaddr __TEXT 0x10000 %t/preload.o -o %t/base-conflict 2>&1 | FileCheck %s --check-prefix=BASE-CONFLICT
# RUN: not ld64.lld -arch m68k -static -preload -segalign 0x10 -segaddr __TEXT 0x10000 -segaddr __DATA 0x10000 %t/preload.o -o %t/overlap 2>&1 | FileCheck %s --check-prefix=OVERLAP
# RUN: not ld64.lld -arch m68k -static -preload -segalign 0x10 -segaddr __TEXT 0xfffffff0 %t/preload.o -o %t/overflow 2>&1 | FileCheck %s --check-prefix=OVERFLOW
# RUN: not ld64.lld -arch m68k -static -preload -segalign 0x10 -segaddr __MISSING 0x10000 %t/preload.o -o %t/unknown 2>&1 | FileCheck %s --check-prefix=UNKNOWN
# RUN: not ld64.lld -arch m68k -static -preload -execute %t/preload.o -o %t/conflicting-kind 2>&1 | FileCheck %s --check-prefix=KIND
# RUN: not ld64.lld -arch m68k -static -segaddr __TEXT 0x10000 %t/preload.o -o %t/segaddr-without-preload 2>&1 | FileCheck %s --check-prefix=WITHOUT-PRELOAD
# RUN: not ld64.lld -arch m68040 -static -preload -segaddr __TEXT 0x10000 %t/preload.o -o %t/bad-arch 2>&1 | FileCheck %s --check-prefix=BAD-ARCH
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/unsupported-segment.s -o %t/unsupported-segment.o
# RUN: not ld64.lld -arch m68k -static -preload -segaddr __TEXT 0x10000 %t/unsupported-segment.o -o %t/unsupported-segment 2>&1 | FileCheck %s --check-prefix=UNSUPPORTED-SEGMENT
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/execute.s -o %t/execute.o
# RUN: not ld64.lld -arch m68k -static -preload -segalign 1 -segaddr __TEXT 0xfffffffe %t/execute.o -o %t/empty-data-overflow 2>&1 | FileCheck %s --check-prefix=EMPTY-DATA-OVERFLOW
# RUN: ld64.lld -arch m68k -static -e _main %t/execute.o -o %t/execute
# RUN: llvm-objdump --macho --all-headers %t/execute | FileCheck %s --check-prefix=EXECUTE
# RUN: llvm-mc -triple=x86_64-apple-macosx10.15 -filetype=obj %t/modern-execute.s -o %t/modern-execute.o
# RUN: ld64.lld -arch x86_64 -platform_version macos 10.15 10.15 -e _main %t/modern-execute.o -o %t/modern-execute
# RUN: llvm-objdump --macho --all-headers %t/modern-execute | FileCheck %s --check-prefix=MODERN

# PRELOAD: MH_MAGIC
# PRELOAD-SAME: PRELOAD
# PRELOAD-NOT: segname __PAGEZERO
# PRELOAD: segname __TEXT
# PRELOAD-NOT: segname __PAGEZERO
# PRELOAD: segname __DATA
# PRELOAD: cmd LC_UNIXTHREAD
# PRELOAD-NOT: segname __PAGEZERO
# PRELOAD-NOT: cmd LC_LOADFVMLIB
# PRELOAD-NOT: cmd LC_LOAD_DYLINKER

# BAD-ALIGN: error: -segalign must be a power of two
# BAD-ALIGN-HEX: error: -segalign: number expected
# BAD-ADDRESS: error: -segaddr __TEXT address 0x10001 is not aligned
# DUPLICATE: error: duplicate -segaddr for segment __TEXT
# BASE-CONFLICT: error: -image_base cannot be combined with -segaddr __TEXT
# OVERLAP: error: -segaddr __DATA overlaps the preceding segment
# OVERFLOW: error: M68k NeXTSTEP -preload section __text exceeds 32-bit output limits
# UNKNOWN: error: -segaddr names a segment that is not present: __MISSING
# KIND: error: -preload cannot be combined with -bundle, -dylib, or -execute
# WITHOUT-PRELOAD: error: -segaddr and -segalign are supported only with M68k NeXTSTEP -preload
# BAD-ARCH: error:
# EMPTY-DATA-OVERFLOW: error: M68k NeXTSTEP -preload segment __DATA exceeds 32-bit Mach-O segment limits
# UNSUPPORTED-SEGMENT: error: M68k NeXTSTEP -preload does not support payload segment __DATA_CONST
# PRELOAD-NM-DAG: {{[0-9a-f]+}} (__DATA,__bss) external __DATA__bss__begin
# PRELOAD-NM-DAG: {{[0-9a-f]+}} (__DATA,data) external __DATA__end
# PRELOAD-NM-DAG: {{[0-9a-f]+}} (__DATA,data) external __DATAdata__begin
# EXECUTE: MH_MAGIC
# EXECUTE-SAME: EXECUTE
# EXECUTE: segname __PAGEZERO
# EXECUTE: cmd LC_UNIXTHREAD
# MODERN: MH_MAGIC
# MODERN-SAME: EXECUTE
# MODERN: segname __PAGEZERO
# MODERN: cmd LC_MAIN

#--- preload.s
.section __TEXT,__text
.globl _first
_first:
  moveq #0, %d0
  rts
  .long __DATA__end
  .long __DATA__bss__begin
.globl _other
_other:
  moveq #1, %d0
  rts
  .long __DATAdata__begin
.section __DATA,data
.globl _datum
_datum:
  .long 0x12345678
.zerofill __DATA,__bss,_bss,16

#--- unsupported-segment.s
.section __TEXT,__text
.globl _first
_first:
  moveq #0, %d0
  rts
.section __DATA_CONST,__const
  .long 0x12345678

#--- execute.s
.section __TEXT,__text
.globl _main
_main:
  rts

#--- modern-execute.s
.section __TEXT,__text
.globl _main
_main:
  retq
