# RUN: llvm-mc -triple ia16-none-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=SECTION-BANG
# RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=SECTION-AMP
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=SYMBOL-BANG
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=SYMBOL-AMP
# RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=RELOCS

# GNU IA-16 segmented ELF defines the segment-base auxiliaries at offset zero
# in zero-size, read-only companion sections.  Allocation/code identity and
# the ordinary symbol's binding and visibility are retained.
# SECTION-BANG: Name: .text.far!
# SECTION-BANG: Type: SHT_PROGBITS
# SECTION-BANG: Flags [
# SECTION-BANG-DAG: SHF_ALLOC
# SECTION-BANG-DAG: SHF_EXECINSTR
# SECTION-BANG-NOT: SHF_WRITE
# SECTION-BANG: ]
# SECTION-BANG: Size: {{(0|0x0)}}

# SECTION-AMP: Name: .text.far&
# SECTION-AMP: Type: SHT_PROGBITS
# SECTION-AMP: Flags [
# SECTION-AMP-DAG: SHF_ALLOC
# SECTION-AMP-DAG: SHF_EXECINSTR
# SECTION-AMP-NOT: SHF_WRITE
# SECTION-AMP: ]
# SECTION-AMP: Size: {{(0|0x0)}}

# SYMBOL-BANG: Name: far_target!
# SYMBOL-BANG-NEXT: Value: 0x0
# SYMBOL-BANG-NEXT: Size: 0
# SYMBOL-BANG-NEXT: Binding: Global
# SYMBOL-BANG-NEXT: Type: None
# SYMBOL-BANG-NEXT: Other [ (0x2)
# SYMBOL-BANG-NEXT: STV_HIDDEN (0x2)
# SYMBOL-BANG-NEXT: ]
# SYMBOL-BANG-NEXT: Section: .text.far!

# SYMBOL-AMP: Name: far_target&
# SYMBOL-AMP-NEXT: Value: 0x0
# SYMBOL-AMP-NEXT: Size: 0
# SYMBOL-AMP-NEXT: Binding: Global
# SYMBOL-AMP-NEXT: Type: None
# SYMBOL-AMP-NEXT: Other [ (0x2)
# SYMBOL-AMP-NEXT: STV_HIDDEN (0x2)
# SYMBOL-AMP-NEXT: ]
# SYMBOL-AMP-NEXT: Section: .text.far&

# RELOCS: R_386_16 far_target 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB16 far_target! 0x0
# RELOCS-NEXT: {{.*}}R_386_SEG16 far_target! 0x0

.text
lcallw $"far_target!"@SEG16, $far_target+5

.section .text.far$,"ax",@progbits
.globl far_target
.hidden far_target
.type far_target,@function
far_target:
  retw
.size far_target, .-far_target
