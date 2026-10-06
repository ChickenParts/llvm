; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-objdump -d %t | FileCheck %s --check-prefix=DIS

; M68020 full-format PC-index operands remain available when the brief signed
; eight-bit displacement or unit-scale index cannot represent the request.
; CHECK: jmp (128,%pc,%d0.L)
; CHECK-SAME: encoding: [0x4e,0xfb,0x09,0x30,0x00,0x00,0x00,0x80]
jmp (128,%pc,%d0)
; CHECK: jmp (70000,%pc,%d0.L*8)
; CHECK-SAME: encoding: [0x4e,0xfb,0x0f,0x30,0x00,0x01,0x11,0x70]
jmp (70000,%pc,%d0*8)
; The current JMP brief instruction form accepts long indexes; word indexes keep
; their existing full-format encoding.
; CHECK: jmp (0,%pc,%d1.W)
; CHECK-SAME: encoding: [0x4e,0xfb,0x11,0x30,0x00,0x00,0x00,0x00]
jmp (0,%pc,%d1.w)
; CHECK: jmp (0,%pc,%d1.W*2)
; CHECK-SAME: encoding: [0x4e,0xfb,0x13,0x30,0x00,0x00,0x00,0x00]
jmp (0,%pc,%d1.w*2)
; Keep the existing full PC-displacement form available with no index.
; CHECK: jmp (0,%pc)
; CHECK-SAME: encoding: [0x4e,0xfb,0x09,0x70,0x00,0x00,0x00,0x00]
jmp (0,%pc)

; DIS: jmp (128,%pc,%d0.L)
; DIS: jmp (70000,%pc,%d0.L*8)
; DIS: jmp (0,%pc,%d1.W)
; DIS: jmp (0,%pc,%d1.W*2)
; DIS: jmp (0,%pc)
