# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/caller.s -o %t/caller.o
# RUN: not ld.lld -m elf_ia16 -Ttext=0 %t/caller.o -o %t/bad 2>&1 | FileCheck %s --check-prefix=UNDEF
# RUN: ld.lld -m elf_ia16 -Ttext=0 --unresolved-symbols=ignore-all %t/caller.o -o %t/ignored
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj %t/callee.s -o %t/callee.o
# RUN: llvm-ar rcs %t/runtime.a %t/callee.o
# RUN: ld.lld -m elf_ia16 -T %t/layout.ld %t/caller.o %t/runtime.a -o %t/good
# RUN: llvm-readobj --hex-dump=.text %t/good | FileCheck %s --check-prefix=GOOD
# UNDEF: error: undefined symbol: missing_runtime
# UNDEF: caller.o:(.text+0x1)
# GOOD: 0x00000000 e80100c3 c3

#--- caller.s
.text
.globl _start
_start:
callw missing_runtime
retw
#--- callee.s
.text
.globl missing_runtime
missing_runtime:
retw

#--- layout.ld
SECTIONS { .text 0 : { */caller.o(.text) *(.text) } }
