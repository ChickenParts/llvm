# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

# A forward absolute expression outside the range fails when its fixup resolves.
stop #late_out_of_range
.set late_out_of_range, 65536
# CHECK: error: immediate operand out of range
