# RUN: not llvm-mc -triple=m68k -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=INVALID

# Sun syntax keeps the same address/data register constraints and selectors.
# INVALID: error: bit-field memory base must be an address register
bfextu d1@{d0:d1},d0
# INVALID: error: bit-field offset register must be a data register
bfextu a0@{a1:d1},d0
# INVALID: error: bit-field width register must be a data register
bfextu a0@{d0:a1},d0
# INVALID: error: expected : between bit-field selectors
bfextu a0@{d0 d1},d0

# Predecrement and postincrement are not valid bit-field memory operands.
# INVALID-COUNT-2: error:
bfextu a0@+{d0:d1},d0
bfextu a0@-{d0:d1},d0
