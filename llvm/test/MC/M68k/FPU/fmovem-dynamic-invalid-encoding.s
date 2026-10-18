# RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t
# RUN: llvm-objdump --mcpu=M68040 -d %t | FileCheck %s --check-prefix=M68040
# RUN: llvm-objdump --mcpu=M68000 -d %t \
# RUN:   | sed -n '/Disassembly/,$p' \
# RUN:   | FileCheck %s --check-prefix=M68000

# The dynamic format reserves bit 7 and bits 3:0 of the register-list field.
# Those encodings must stay undecoded, and the secondary decoder is FPU-gated.
.short 0xf210, 0xf880
.short 0xf210, 0xf801

# M68040: <unknown>
# M68040: <unknown>
# M68000-NOT: fmovem
# M68000: <unknown>
# M68000: <unknown>
