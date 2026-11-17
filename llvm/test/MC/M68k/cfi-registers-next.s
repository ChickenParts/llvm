# RUN: llvm-mc -triple=m68k-apple-nextstep -filetype=obj %s -o %t
# RUN: llvm-dwarfdump --debug-frame %t | FileCheck %s
# RUN: llvm-readobj --hex-dump=__debug_frame %t | FileCheck %s --check-prefix=ENCODING
# The historical NeXT compiler used STABS numbering: PC 17, FP0 18, FP6 24.
# This checks our Mach-O mapping for consistency, not historical DWARF ABI.
# CHECK: Return address column: 17
# The dumper's register labels use the ELF convention, so inspect the Mach-O
# encoding directly: DW_CFA_offset PC(17)/1, FP0(18)/3 and FP6(24)/6.
# ENCODING: 0f049101
# ENCODING: 92039806
.cfi_sections .debug_frame
.text
foo:
.cfi_startproc
.cfi_offset %fp0, -12
.cfi_offset %fp6, -24
rts
.cfi_endproc
