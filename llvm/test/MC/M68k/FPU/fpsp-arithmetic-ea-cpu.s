# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=NOFPU
# RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d --mcpu=M68000 %t.o \
# RUN:   | FileCheck %s --check-prefix=NOFPU-DIS

; The new arithmetic source forms require an enabled 68881-compatible FPU.
fadd.s (%a0), %fp0
# NOFPU: error: instruction requires a CPU feature not currently enabled
fdiv.d (%a1)+, %fp1
# NOFPU: error: instruction requires a CPU feature not currently enabled
fcmp.x -(%a2), %fp2
# NOFPU: error: instruction requires a CPU feature not currently enabled

; With FPU decoding disabled, the same bytes remain undecoded.
# NOFPU-DIS: f2 10 {{.*}}<unknown>
# NOFPU-DIS: f2 19 {{.*}}<unknown>
# NOFPU-DIS: f2 22 {{.*}}<unknown>
