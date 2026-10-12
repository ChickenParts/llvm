; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU
; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=RANGE

or.l #128, (0x0200d000,%a5)
or.l #128, (0x100000000,%a5)

; The M68000 parser rejects index-suppressed full-format EAs as invalid
; operands; the encoding is only defined on 68020 and later.
; CPU: error: invalid operand for instruction
; CPU: error: invalid operand for instruction
; RANGE: error: invalid operand for instruction
