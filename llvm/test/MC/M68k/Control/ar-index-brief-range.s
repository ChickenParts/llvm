; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=FULL
; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU

; These displacements require full format on a 68020+, and must be rejected
; on a 68000 instead of silently truncating to the brief displacement byte.
; FULL: jmp (128:w,%a0,%d1.W)
; FULL-SAME: encoding: [0x4e,0xf0,0x11,0x20,0x00,0x80]
jmp (128,%a0,%d1.w)
; FULL: jmp (-129:w,%sp,%d1.W)
; FULL-SAME: encoding: [0x4e,0xf7,0x11,0x20,0xff,0x7f]
jmp (-129,%a7,%d1.w)
; FULL: lea (128:w,%a0,%d1.W), %a1
; FULL-SAME: encoding: [0x43,0xf0,0x11,0x20,0x00,0x80]
lea (128,%a0,%d1.w),%a1
; FULL: lea (-129:w,%sp,%d1.W), %a1
; FULL-SAME: encoding: [0x43,0xf7,0x11,0x20,0xff,0x7f]
lea (-129,%a7,%d1.w),%a1
; FULL: move.l (128:w,%a0,%d1.W), %d0
; FULL-SAME: encoding: [0x20,0x30,0x11,0x20,0x00,0x80]
move.l (128,%a0,%d1.w),%d0
; CPU-COUNT-5: error:
