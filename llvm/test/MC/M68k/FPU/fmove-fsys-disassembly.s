; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o
; RUN: llvm-objdump --mcpu=M68040 -d %t.o | FileCheck %s --check-prefix=M68040
; RUN: llvm-objdump --mcpu=M68000 -d %t.o | FileCheck %s --check-prefix=M68000

; M68040 decodes all FP system-register selectors in both directions and keeps
; each instruction at four bytes. The ordinary data-register moves following
; them ensure the extension word does not become a false CMP/SUB instruction.
; ENC: fmove.l %fpcr, %d0
; ENC-SAME: [0xf2,0x00,0xb0,0x00]
; ENC: fmove.l %d0, %fpcr
; ENC-SAME: [0xf2,0x00,0x90,0x00]
; ENC: fmove.l %fpsr, %d2
; ENC-SAME: [0xf2,0x02,0xa8,0x00]
; ENC: fmove.l %d2, %fpsr
; ENC-SAME: [0xf2,0x02,0x88,0x00]
; ENC: fmove.l %fpiar, %a3
; ENC-SAME: [0xf2,0x0b,0xa4,0x00]
; ENC: fmove.l %a3, %fpiar
; ENC-SAME: [0xf2,0x0b,0x84,0x00]
; ENC: fmove.d (16,%sp), %fp0
; ENC: fmove.l %fp0, %d0

; M68040: fmove.l %fpcr, %d0
; M68040-NEXT: 4: {{.*}} fmove.l %d0, %fpcr
; M68040-NEXT: 8: {{.*}} fmove.l %fpsr, %d2
; M68040-NEXT: c: {{.*}} fmove.l %d2, %fpsr
; M68040-NEXT: 10: {{.*}} fmove.l %fpiar, %a3
; M68040-NEXT: 14: {{.*}} fmove.l %a3, %fpiar
; M68040-NEXT: 18: {{.*}} fmove.d (16,%sp), %fp0
; M68040-NEXT: 1e: {{.*}} fmove.l %fp0, %d0
; M68040-NEXT: 22: {{.*}} <unknown>
; M68040-NEXT: 24: {{.*}} <unknown>
; M68040-NEXT: 26: {{.*}} <unknown>
; M68040-NEXT: 28: {{.*}} <unknown>

; The same bytes must not decode as FPU instructions when the selected CPU
; lacks the supported FPU feature.
; M68000-NOT: fmove[.]
; M68000: <unknown>
; M68000-NOT: fmove[.]

fmove.l %fpcr, %d0
fmove.l %d0, %fpcr
fmove.l %fpsr, %d2
fmove.l %d2, %fpsr
fmove.l %fpiar, %a3
fmove.l %a3, %fpiar
fmove.d (16,%sp), %fp0
fmove.l %fp0, %d0

; Reserved selector 001 is not a valid FPCSC register, and selector 010 is not
; a valid FPIC register. Keep these raw encodings unknown instead of aliasing
; the neighboring FPU control registers.
.long 0xf200a400
.long 0xf20ba800
