# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -filetype=obj -triple=ia16-pc-msdos-omf %t/ref.s -o %t/ref.obj
# RUN: llvm-mc -filetype=obj -triple=ia16-pc-msdos-omf %t/def.s -o %t/def.obj
# RUN: llvm-readobj --relocations %t/ref.obj | FileCheck %s --check-prefix=RELOC
# RUN: ld.lld -m elf_ia16 -T %t/layout.ld -e _start %t/ref.obj %t/def.obj -o %t/output
# RUN: llvm-objdump --triple=ia16-pc-none-elf -d %t/output | FileCheck %s

# RELOC-DAG: Offset: 0x3
# RELOC-DAG: SelfRelative: No
# RELOC-DAG: Offset: 0x8
# RELOC-DAG: SelfRelative: No
# RELOC-DAG: Offset: 0xB
# RELOC-DAG: SelfRelative: Yes
# CHECK-LABEL: <_start>:
# CHECK: movw $0x102a, -0x18(%bp)
# CHECK-NEXT: movw $0x102a, -0x17(%bp)
# CHECK-NEXT: callw 0x102b <extfunc>

#--- ref.s
.section .text,"ax",@progbits
.globl _start
_start:
  movw $target, -24(%bp)
  movw $target, -23(%bp)
  callw extfunc
  retw

#--- def.s
.section .text,"ax",@progbits
.globl target
target:
  retw
.globl extfunc
extfunc:
  retw

#--- layout.ld
SECTIONS {
  . = 0x1000;
  .text : { *(.text) }
}
