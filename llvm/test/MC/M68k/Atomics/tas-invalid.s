# RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s

# TAS rejects address-register direct, immediate, PC-relative, full-format
# indexed EAs on the 68000, and absolute values outside the selected width.
# CHECK-COUNT-10: error:
tas %a0
tas #1
tas (0,%pc)
tas (0,%pc,%d0)
tas 0x10000:w
tas -32769:w
tas 0x100000000:l
tas -2147483649:l
tas 0x100000000
tas (0x0200d000,%a5)
