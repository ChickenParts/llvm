; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s

; TAS only accepts data-alterable EAs: no address-register direct, immediate,
; PC-relative, unsized absolute, or out-of-range absolute operands. Full-format
; indexed EAs also require the 68020 or later.
; CHECK-COUNT-8: error:
tas %a0
tas #1
tas (0,%pc)
tas (0,%pc,%d0)
tas 0x1234
tas 0x10000:w
tas 0x100000000:l
tas (0x0200d000,%a5)
