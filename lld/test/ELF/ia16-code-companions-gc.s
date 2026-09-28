# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/input.s -o %t.o
# RUN: ld.lld -m elf_ia16 --gc-sections --orphan-handling=error -T %t/script %t.o -o %t.exe
# RUN: llvm-objdump -s --section=.text %t.exe | FileCheck %s --check-prefix=TEXT
# RUN: llvm-readobj --sections %t.exe | FileCheck %s --check-prefix=SECTIONS
# RUN: not ld.lld -m elf_ia16 --gc-sections --orphan-handling=error -T %t/unmatched.ld %t.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=REAL-ORPHAN

# A live function's empty SEGELF code companions are placed with its code and
# do not count as unhandled orphans. Unreferenced functions and their
# companions stay discarded by --gc-sections. A real unmatched data section
# must still trigger --orphan-handling=error.
# TEXT: Contents of section .text:
# TEXT-NEXT: 1000 b80000e8 0100c3c3 ........{{ *$}}
# SECTIONS: Name: .text (
# SECTIONS-NOT: Name: .text.dead
# SECTIONS-NOT: Name: .text.start!
# SECTIONS-NOT: Name: .text.start&
# SECTIONS-NOT: Name: .text.callee!
# SECTIONS-NOT: Name: .text.callee&
# REAL-ORPHAN: .data.mystery

#--- input.s
.section .text.start,"ax",@progbits
.code16
.globl _start
_start:
  movw $mystery, %ax
  callw callee
  retw

.section .text.callee,"ax",@progbits
.globl callee
callee:
  retw

.section .text.dead,"ax",@progbits
.globl dead_function
dead_function:
  retw

.section .data.mystery,"aw",@progbits
.globl mystery
mystery:
  .word 0

#--- script
ENTRY(_start)
SECTIONS {
  .text 0x1000 : { *(.text.start) *(.text.callee) }
  .data 0 : { *(.data.mystery) }
  /DISCARD/ : { *(.comment) *(.note*) }
  .symtab 0 : { *(.symtab) }
  .shstrtab 0 : { *(.shstrtab) }
  .strtab 0 : { *(.strtab) }
}

#--- unmatched.ld
ENTRY(_start)
SECTIONS {
  .text 0x1000 : { *(.text.start) *(.text.callee) }
  /DISCARD/ : { *(.comment) *(.note*) }
  .symtab 0 : { *(.symtab) }
  .shstrtab 0 : { *(.shstrtab) }
  .strtab 0 : { *(.strtab) }
}
