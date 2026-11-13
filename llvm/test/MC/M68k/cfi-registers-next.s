# RUN: llvm-mc -triple=m68k-apple-nextstep -filetype=obj %s -o %t
# RUN: llvm-dwarfdump --debug-frame %t | FileCheck %s
# The historical NeXT compiler used STABS numbering: PC 17, FP0 18, FP6 24.
# This checks our Mach-O mapping for consistency, not historical DWARF ABI.
# CHECK: Return address column: 17
# CHECK: DW_CFA_offset: reg17 -4
# CHECK: DW_CFA_offset: FP0 -12
# CHECK: DW_CFA_offset: FP6 -24
.cfi_sections .debug_frame
.text
foo:
.cfi_startproc
.cfi_offset %fp0, -12
.cfi_offset %fp6, -24
rts
.cfi_endproc
