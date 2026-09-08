# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/input.s -o %t.o
# RUN: ld.lld -m elf_ia16 -Ttext=0x11200 %t.o -o %t.exe
# RUN: llvm-objdump -s --section=.calls %t.exe | FileCheck %s --check-prefix=DEFAULT
# RUN: ld.lld -m elf_ia16 -r %t.o -o %t.partial.o
# RUN: ld.lld -m elf_ia16 -Ttext=0x11200 %t.partial.o -o %t.partial
# RUN: llvm-objdump -s --section=.calls %t.partial | FileCheck %s --check-prefix=DEFAULT
# RUN: ld.lld -m elf_ia16 -T %t/explicit.ld %t.o -o %t.explicit
# RUN: llvm-objdump -s --section=.calls %t.explicit | FileCheck %s --check-prefix=EXPLICIT
#
# An orphan GNU companion for a function section belongs at its containing
# code output-section origin. Explicit linker-script placement is authoritative.
# DEFAULT: 9a390020 11
# EXPLICIT: 9a390200 11
#--- input.s
.text
.space 0x34
.section .text.callee,"ax",@progbits
.globl callee
callee:
 nop
.section .calls,"ax",@progbits
lcallw $"callee!"@SEG16, $callee+5
#--- explicit.ld
SECTIONS {
  .text.callee! 0x11000 : { *(.text.callee!) }
  .text 0x11200 : { *(.text) *(.text.callee) }
  .calls 0x20000 : { *(.calls) }
}
