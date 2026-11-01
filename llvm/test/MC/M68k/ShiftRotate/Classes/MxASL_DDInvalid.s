# RUN: not llvm-mc -triple=m68k -show-encoding %s 2>&1 | FileCheck %s

# Register-count shifts require data registers for both the count and target.
asl.l %a0, %d1
asl.l %d0, %a1

# CHECK: error:
# CHECK: error:
