# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d --mcpu=M68000 %t.o | FileCheck %s --check-prefix=DIS

.text
.short 0xc088, 0xc048, 0x8088, 0x8048

# These EA mode 001 words must not decode as logical operations with An.
# DIS-COUNT-4: <unknown>
