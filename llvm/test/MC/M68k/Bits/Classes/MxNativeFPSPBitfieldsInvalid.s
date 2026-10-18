# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s

.text

# CHECK: static bit-field offset must be in the range 0..31
bfextu a0@{#32:#1},d0

# CHECK: static bit-field width must be in the range 1..32
bfextu d4{d3:#0},d0

# CHECK: dynamic bit-field base must be a data register
bfextu a0{d3:#4},d0
