# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=0 --defsym=VARIANT=0 %t/input.s -o %t-SEG16-local.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SEG16-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SEG16-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 --gc-sections -e call_site -T %t/default.ld %t-SEG16-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=GC-AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SEG16-local.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SEG16
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SEG16-local.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SEG16
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=0 --defsym=VARIANT=1 %t/input.s -o %t-SEG16-named.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SEG16-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SEG16-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SEG16-named.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SEG16
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SEG16-named.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SEG16
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=0 --defsym=VARIANT=2 %t/input.s -o %t-SEG16-section.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SEG16-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SEG16-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SEG16-section.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SEG16
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SEG16-section.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SEG16
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=1 --defsym=VARIANT=0 %t/input.s -o %t-SUB16-local.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SUB16-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SUB16-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SUB16-local.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SUB16
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SUB16-local.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SUB16
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=1 --defsym=VARIANT=1 %t/input.s -o %t-SUB16-named.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SUB16-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SUB16-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SUB16-named.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SUB16
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SUB16-named.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SUB16
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=1 --defsym=VARIANT=2 %t/input.s -o %t-SUB16-section.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SUB16-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SUB16-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SUB16-section.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SUB16
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SUB16-section.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SUB16
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=2 --defsym=VARIANT=0 %t/input.s -o %t-SUB32-local.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SUB32-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SUB32-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SUB32-local.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SUB32
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SUB32-local.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SUB32
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=2 --defsym=VARIANT=1 %t/input.s -o %t-SUB32-named.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SUB32-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SUB32-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SUB32-named.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SUB32
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SUB32-named.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SUB32
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=2 --defsym=VARIANT=2 %t/input.s -o %t-SUB32-section.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SUB32-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SUB32-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SUB32-section.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SUB32
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SUB32-section.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SUB32
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=3 --defsym=VARIANT=0 %t/input.s -o %t-SEGRELATIVE-local.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SEGRELATIVE-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SEGRELATIVE-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SEGRELATIVE-local.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SEGRELATIVE
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SEGRELATIVE-local.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SEGRELATIVE
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=3 --defsym=VARIANT=1 %t/input.s -o %t-SEGRELATIVE-named.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SEGRELATIVE-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SEGRELATIVE-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SEGRELATIVE-named.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SEGRELATIVE
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SEGRELATIVE-named.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SEGRELATIVE
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=3 --defsym=VARIANT=2 %t/input.s -o %t-SEGRELATIVE-section.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-SEGRELATIVE-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-SEGRELATIVE-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-SEGRELATIVE-section.o -o %t.default
# RUN: llvm-objdump -s --section=.calls %t.default | FileCheck %s --check-prefix=DEFAULT-SEGRELATIVE
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-SEGRELATIVE-section.o -o %t.same
# RUN: llvm-objdump -s --section=.calls %t.same | FileCheck %s --check-prefix=SAME-SEGRELATIVE
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=4 --defsym=VARIANT=0 %t/input.s -o %t-PAIR16-local.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-PAIR16-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-PAIR16-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-PAIR16-local.o -o %t.default
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-PAIR16-local.o -o %t.same
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=4 --defsym=VARIANT=1 %t/input.s -o %t-PAIR16-named.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-PAIR16-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-PAIR16-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-PAIR16-named.o -o %t.default
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-PAIR16-named.o -o %t.same
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=4 --defsym=VARIANT=2 %t/input.s -o %t-PAIR16-section.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-PAIR16-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-PAIR16-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-PAIR16-section.o -o %t.default
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-PAIR16-section.o -o %t.same
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=5 --defsym=VARIANT=0 %t/input.s -o %t-PAIR32-local.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-PAIR32-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-PAIR32-local.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-PAIR32-local.o -o %t.default
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-PAIR32-local.o -o %t.same
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=5 --defsym=VARIANT=1 %t/input.s -o %t-PAIR32-named.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-PAIR32-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-PAIR32-named.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-PAIR32-named.o -o %t.default
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-PAIR32-named.o -o %t.same
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj --defsym=KIND=5 --defsym=VARIANT=2 %t/input.s -o %t-PAIR32-section.o
# RUN: not ld.lld -m elf_ia16 -T %t/fixed.ld %t-PAIR32-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: not ld.lld -m elf_ia16 -T %t/fixed-second.ld %t-PAIR32-section.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=AMBIG
# RUN: ld.lld -m elf_ia16 -T %t/default.ld %t-PAIR32-section.o -o %t.default
# RUN: ld.lld -m elf_ia16 -T %t/same.ld %t-PAIR32-section.o -o %t.same
# DEFAULT-SEG16: 0030 04000000
# DEFAULT-SUB16: 0030 c0ff0000
# DEFAULT-SUB32: 0030 c0ffffff
# DEFAULT-SEGRELATIVE: 0030 04000000
# SAME-SEG16: 0030 ffff0000
# SAME-SUB16: 0030 00000000
# SAME-SUB32: 0030 00000000
# SAME-SEGRELATIVE: 0030 ffff0000
# AMBIG: ambiguous IA-16 companion with fixed segment layout
# GC-AMBIG: ambiguous IA-16 companion association with --gc-sections
#--- input.s
.section .text.foo,"ax",@progbits
.globl a
a: nop
.section .text.foo$,"ax",@progbits
.globl b
b: nop
.section ".text.foo!","a",@progbits
.local aux
aux:
.globl "foo!"
"foo!":
.section .calls,"ax",@progbits
.globl call_site
call_site:
.long 0
.macro use_reloc kind
.if VARIANT == 0
  .reloc .-4, \kind, aux
.elseif VARIANT == 1
  .reloc .-4, \kind, "foo!"
.else
  .reloc .-4, \kind, ".text.foo!"
.endif
.endm
.if KIND == 0
  use_reloc R_386_SEG16
.elseif KIND == 1
  use_reloc R_386_SUB16
.elseif KIND == 2
  use_reloc R_386_SUB32
.elseif KIND == 3
  use_reloc R_386_SEGRELATIVE
.elseif KIND == 4
  .reloc .-4, R_386_16, a
  use_reloc R_386_SUB16
.else
  .reloc .-4, R_386_32, a
  use_reloc R_386_SUB32
.endif
#--- fixed.ld
__ia16_selector_.one = 0xffff;
__ia16_offset_origin_.one = 0;
SECTIONS { .one 0x10 : { *(.text.foo) } .two 0x20 : { *(.text.foo$) } .calls 0x30 : { *(.calls) } .aux 0x40 : { *(.text.foo!) } }
#--- fixed-second.ld
__ia16_selector_.two = 0x1234;
__ia16_offset_origin_.two = 0;
SECTIONS { .one 0x10 : { *(.text.foo) } .two 0x20 : { *(.text.foo$) } .calls 0x30 : { *(.calls) } .aux 0x40 : { *(.text.foo!) } }
#--- default.ld
SECTIONS { .one 0x10 : { *(.text.foo) } .two 0x20 : { *(.text.foo$) } .calls 0x30 : { *(.calls) } .aux 0x40 : { *(.text.foo!) } }
#--- same.ld
__ia16_selector_.one = 0xffff;
__ia16_offset_origin_.one = 0;
SECTIONS { .one 0x10 : { *(.text.foo) *(.text.foo$) } .calls 0x30 : { *(.calls) } .aux 0x40 : { *(.text.foo!) } }
