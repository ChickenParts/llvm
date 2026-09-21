# RUN: llvm-mc -triple=vax -filetype=obj %s -o %t
# RUN: llvm-readobj --sections --section-data --relocations %t | FileCheck %s
# RUN: llvm-dwarfdump --eh-frame %t | FileCheck %s --check-prefix=FRAME

# Data already points at the fixup field: adding the fragment offset twice
# corrupts the following bytes and the FDE's CIE pointer.
# CHECK: Name: .data
# CHECK: A5080000 0008005A
# CHECK: Name: .eh_frame
# CHECK: 0010: 1B000000 10000000 18000000 00000000
# CHECK: R_VAX_PC8 sample 0x1
# CHECK: R_VAX_PC16 sample 0x2
# CHECK: R_VAX_PC32 sample 0x4
# CHECK: R_VAX_PC32 .text 0x4
# FRAME: FDE cie=00000000 pc=00000000...00000003
# FRAME: DW_CFA_def_cfa: SP +4

.data
.Lbegin:
.byte 0xa5
.long .Lend - .Lbegin
.short .Lend - .Lbegin
.byte 0x5a
.Lend:

# Generic symbol-minus-PC data uses the field start, so its relocation addend
# compensates for VAX ELF's field-end PC base. Instruction fixups do not.
.section .rodata.pcrel,"a"
.byte sample-.
.short sample-.
.long sample-.

.text
.globl sample
sample:
.cfi_startproc
.cfi_def_cfa 14, 4
.short 0
ret
.cfi_endproc
