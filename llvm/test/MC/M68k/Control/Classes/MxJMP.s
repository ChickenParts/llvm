; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s

; CHECK:      jmp  (%a0)
; CHECK-SAME: encoding: [0x4e,0xd0]
jmp	(%a0)

; Address-register displacement jumps are used by A5-relative segment veneers.
; CHECK:      jmp (42,%a5)
; CHECK-SAME: encoding: [0x4e,0xed,0x00,0x2a]
jmp (42,%a5)
; CHECK:      jmp (0,%a0)
; CHECK-SAME: encoding: [0x4e,0xe8,0x00,0x00]
jmp (0,%a0)
; CHECK:      jmp (-32768,%a0)
; CHECK-SAME: encoding: [0x4e,0xe8,0x80,0x00]
jmp (-32768,%a0)
; CHECK:      jmp (32767,%a6)
; CHECK-SAME: encoding: [0x4e,0xee,0x7f,0xff]
jmp (32767,%a6)

; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t
; RUN: llvm-objdump -d %t | FileCheck %s --check-prefix=DIS
; DIS: jmp (%a0)
; DIS: jmp (42,%a5)
; DIS: jmp (0,%a0)
; The existing displacement decoder prints the raw unsigned 16-bit immediate.
; DIS: jmp (32768,%a0)
; DIS: jmp (32767,%a6)
