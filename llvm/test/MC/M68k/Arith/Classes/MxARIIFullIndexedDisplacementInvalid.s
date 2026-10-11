; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU
; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=RANGE
; RUN: echo 'jmp (128,%a0,%d1.w)' | llvm-mc -triple=m68k -mcpu=M68020 -show-encoding | FileCheck %s --check-prefix=CPU20
; RUN: echo 'jmp (-128,%a0,%d1.w)' | llvm-mc -triple=m68k -mcpu=M68000 -show-encoding | FileCheck %s --check-prefix=BRIEF-NEG
; RUN: echo 'jmp (127,%a0,%d1.w)' | llvm-mc -triple=m68k -mcpu=M68000 -show-encoding | FileCheck %s --check-prefix=BRIEF-POS

; Full-format address-register indexed operands require a 68020 or later.
; CPU: error: invalid operand for instruction
jmp (128,%a0,%d1.w)
; CPU20: jmp (128:w,%a0,%d1.W)
; CPU20-SAME: encoding: [0x4e,0xf0,0x11,0x20,0x00,0x80]
; BRIEF-NEG: jmp (-128,%a0,%d1.W)
; BRIEF-NEG-SAME: encoding: [0x4e,0xf0,0x10,0x80]
; BRIEF-POS: jmp (127,%a0,%d1.W)
; BRIEF-POS-SAME: encoding: [0x4e,0xf0,0x10,0x7f]

; A forced brief or word displacement must fit its signed field. Full long
; displacements must fit the encoded 32-bit field.
; RANGE: error: invalid operand for instruction
jmp (128:b,%a0,%d1.w)
; RANGE: error: invalid operand for instruction
jmp (-129:b,%a0,%d1.w)
; RANGE: error: invalid operand for instruction
jmp (32768:w,%a0,%d1.w)
; RANGE: error: invalid operand for instruction
jmp (-32769:w,%a0,%d1.w)
; RANGE: error: invalid operand for instruction
jmp (4294967296:l,%a0,%d1.w)
; RANGE: error: invalid operand for instruction
jmp (-2147483649:l,%a0,%d1.w)
