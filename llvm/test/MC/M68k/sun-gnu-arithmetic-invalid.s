# RUN: not llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

# ADD.B has no address-register destination, and an immediate cannot be a
# SUB destination.
# ERR: error:
addb d0,a0
# ERR: error:
subl d0,#1

# CMPI requires a writable non-address-register destination.
# ERR: error:
cmpw #1,#2

# Operand-sensitive historical aliases must not change canonical spelling.
# ERR: error:
add.l %d0,%a0
# ERR: error:
cmp.w #1,%d2
