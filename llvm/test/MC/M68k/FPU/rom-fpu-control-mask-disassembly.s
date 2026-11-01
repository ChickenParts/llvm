# RUN: llvm-mc -triple=m68k -mcpu=M68020 -mattr=+isa-68881 -filetype=obj %s -o %t
# RUN: llvm-objdump -d --mcpu=M68020 --mattr=+isa-68881 %t | \
# RUN:   FileCheck %s --check-prefix=M68020
# RUN: llvm-objdump -d --mcpu=M68000 %t | FileCheck %s --check-prefix=M68000

# A legal full control mask must reach the secondary decoder table. An all-zero
# mask is reserved, and the final instruction is truncated before its
# displacement word; neither may be accepted as FMOVEM.
.short 0xf228, 0xbc00, 8
.short 0xf228, 0xa000, 8
.short 0xf228, 0xbc00

# M68020: fmovem.l %fpcr/%fpsr/%fpiar, (8,%a0)
# M68020: <unknown>
# M68020: <unknown>

# The fallback decoder must retain its 68881 feature requirement.
# M68000-NOT: fmovem
# M68000: <unknown>
# M68000-NOT: fmovem
