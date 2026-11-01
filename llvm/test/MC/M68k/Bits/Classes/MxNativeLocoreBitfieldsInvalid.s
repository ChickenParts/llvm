# RUN: not llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s 2>&1 | FileCheck %s

.text

# Selector values retain their architectural ranges and selector registers
# must remain data registers.
# CHECK: static bit-field offset must be in the range 0..31
bfffo %d0{#32:#1}, %d1
# CHECK: static bit-field width must be in the range 1..32
bfffo %d0{#0:#0}, %d1
# CHECK: static bit-field width must be in the range 1..32
bfffo %d0{#0:#33}, %d1
# CHECK: bit-field offset register must be a data register
bfclr (%a0){%a1:#1}
# CHECK: expected integer bit-field width
bfset (%a0){%d1:%a1}
# CHECK: static bit-field width must be in the range 1..32
bfclr (%a0){%d0:#0}
# CHECK: static bit-field width must be in the range 1..32
bfset (%a0){%d0:#33}
# Absolute-long is the supported unqualified symbolic memory form; an
# explicit absolute-word bit-field address is not representable in this slice.
# CHECK: absolute bit-field addresses require :l
bfffo external_absolute:w{#0:#6}, %d0
# CHECK: static bit-field offset must be in the range 0..31
bfffo external_absolute:l{#32:#1}, %d0
# CHECK: static bit-field offset must be in the range 0..31
bfffo external_absolute:l{-1:#1}, %d0
# CHECK: static bit-field width must be in the range 1..32
bfffo external_absolute:l{#0:#0}, %d0
# CHECK: static bit-field width must be in the range 1..32
bfffo external_absolute:l{#0:#33}, %d0
