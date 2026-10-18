# RUN: not llvm-mc -triple=m68k -mcpu=M68040 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=INVALID
# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU

# INVALID-COUNT-2: error:
# INVALID-NOT: error:

# Byte immediates must fit the encoded byte, and An direct is not a legal
# floating-point effective-address source.
fcmpb #256,fp0
fabsx a0,fp0

# CPU-COUNT-2: error: instruction requires a CPU feature not currently enabled
# CPU-NOT: error:
fcmpb #-1,fp0
fabsx a0@,fp0
