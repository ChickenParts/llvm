; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o
; RUN: llvm-objdump --mcpu=M68040 -d %t.o | FileCheck %s --check-prefix=M68040
; RUN: llvm-objdump --mcpu=M68000 -d %t.o | FileCheck %s --check-prefix=M68000

; M68040 decodes all FP system-register selectors through data and address
; registers in both directions, keeping each instruction at four bytes. The
; ordinary data-register moves following them catch false CMP/SUB instructions.
; ENC: fmove.l %fpcr, %d0
; ENC-SAME: [0xf2,0x00,0xb0,0x00]
; ENC: fmove.l %d0, %fpcr
; ENC-SAME: [0xf2,0x00,0x90,0x00]
; ENC: fmove.l %fpsr, %d2
; ENC-SAME: [0xf2,0x02,0xa8,0x00]
; ENC: fmove.l %d2, %fpsr
; ENC-SAME: [0xf2,0x02,0x88,0x00]
; ENC: fmove.l %fpiar, %d3
; ENC-SAME: [0xf2,0x03,0xa4,0x00]
; ENC: fmove.l %d3, %fpiar
; ENC-SAME: [0xf2,0x03,0x84,0x00]
; ENC: fmove.l %fpcr, %a0
; ENC-SAME: [0xf2,0x08,0xb0,0x00]
; ENC: fmove.l %a0, %fpcr
; ENC-SAME: [0xf2,0x08,0x90,0x00]
; ENC: fmove.l %fpsr, %a2
; ENC-SAME: [0xf2,0x0a,0xa8,0x00]
; ENC: fmove.l %a2, %fpsr
; ENC-SAME: [0xf2,0x0a,0x88,0x00]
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
; M68040-NEXT: 10: {{.*}} fmove.l %fpiar, %d3
; M68040-NEXT: 14: {{.*}} fmove.l %d3, %fpiar
; M68040-NEXT: 18: {{.*}} fmove.l %fpcr, %a0
; M68040-NEXT: 1c: {{.*}} fmove.l %a0, %fpcr
; M68040-NEXT: 20: {{.*}} fmove.l %fpsr, %a2
; M68040-NEXT: 24: {{.*}} fmove.l %a2, %fpsr
; M68040-NEXT: 28: {{.*}} fmove.l %fpiar, %a3
; M68040-NEXT: 2c: {{.*}} fmove.l %a3, %fpiar
; M68040-NEXT: 30: {{.*}} fmove.d (16,%sp), %fp0
; M68040-NEXT: 36: {{.*}} fmove.l %fp0, %d0
; M68040-NEXT: 3a: {{.*}} <unknown>
; M68040-NEXT: 3c: {{.*}} <unknown>
; M68040-NEXT: 3e: {{.*}} <unknown>
; M68040-NEXT: 40: {{.*}} <unknown>

; The same bytes must not decode as FPU instructions when the selected CPU
; lacks the supported FPU feature.
; M68000-NOT: fmove[.]
; M68000: <unknown>
; M68000-NOT: fmove[.]

fmove.l %fpcr, %d0
fmove.l %d0, %fpcr
fmove.l %fpsr, %d2
fmove.l %d2, %fpsr
fmove.l %fpiar, %d3
fmove.l %d3, %fpiar
fmove.l %fpcr, %a0
fmove.l %a0, %fpcr
fmove.l %fpsr, %a2
fmove.l %a2, %fpsr
fmove.l %fpiar, %a3
fmove.l %a3, %fpiar
fmove.d (16,%sp), %fp0
fmove.l %fp0, %d0

; Selector 000 is reserved in both the FPCSC and FPIC operand classes.
.long 0xf200a000
.long 0xf208a000
