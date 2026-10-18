# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# Absolute-address widths reject out-of-range values. Immediate and PC-relative
# forms are valid and covered by and-absolute-source.s.
# ERR-COUNT-2: error: invalid operand for instruction
andl 0x10000:w,d0
andl 0x100000000:l,d0
