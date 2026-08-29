# RUN: llvm-mc -triple ia16-none-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=TEXT-BANG
# RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=TEXT-AMP
# RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=SECTION-BANG
# RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=SECTION-AMP
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=LOCAL
# RUN: llvm-readobj --symbols %t.o | not grep -E '\.Lunreferenced[!&]'
# RUN: llvm-readobj --sections %t.o | not grep -E '\.segbase\$[!&]'
# RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=RELOCS

# A temporary ordinary target is fleshed out only because its far relocation
# already requested .Llocal_target!. The unused compiler-local label around it
# must not acquire auxiliary symbols.
# LOCAL: Name: .Llocal_target!
# LOCAL-NEXT: Value: 0x0
# LOCAL-NEXT: Size: 0
# LOCAL-NEXT: Binding: Local
# LOCAL-NEXT: Type: None
# LOCAL: Section: .text!

# TEXT-BANG: Name: .text!
# TEXT-BANG: Type: SHT_PROGBITS
# TEXT-BANG: Size: {{(0|0x0)}}
# TEXT-AMP: Name: .text&
# TEXT-AMP: Type: SHT_PROGBITS
# TEXT-AMP: Size: {{(0|0x0)}}

# Section symbols ending in '$' use the GNU fallback spelling without '$'.
# Their auxiliary identities are the origins of the companion sections.
# SECTION-BANG: Name: .segbase!
# SECTION-BANG: Type: SHT_PROGBITS
# SECTION-BANG: Size: {{(0|0x0)}}
# SECTION-AMP: Name: .segbase&
# SECTION-AMP: Type: SHT_PROGBITS
# SECTION-AMP: Size: {{(0|0x0)}}

# Literal offset/subtraction relocations retain the temporary symbol names.
# The ordinary SEG16 fixup may use the companion section symbol, which denotes
# the same segment base while allowing the temporary auxiliary to be discarded
# when no literal relocation needs it.
# RELOCS: R_386_16 .Llocal_target 0x0
# RELOCS-NEXT: {{.*}}R_386_SUB16 .Llocal_target! 0x0
# RELOCS-NEXT: {{.*}}R_386_SEG16 .text! 0x0
# RELOCS: R_386_16 .segbase! 0x0

.text
.Lunreferenced:
  nop
lcallw $".Llocal_target!"@SEG16, $.Llocal_target+3
.Llocal_target:
  retw
movw $".segbase!", %ax

.section .segbase$,"ax",@progbits
  nop
