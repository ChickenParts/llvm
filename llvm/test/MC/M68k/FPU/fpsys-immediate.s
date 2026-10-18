; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o
; RUN: llvm-objdump --mcpu=M68040 -d %t.o | FileCheck %s --check-prefix=DIS
; RUN: llvm-objdump --mcpu=M68040 -d --no-show-raw-insn %t.o | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' | llvm-mc -triple=m68k -mcpu=M68040 -show-encoding | FileCheck %s --check-prefix=ROUNDTRIP

; The immediate EA uses mode 111/register 100. FPCR and FPSR select 100 and
; 010 respectively in the following coprocessor extension word.
; ENC: fmove.l #32, %fpcr
; ENC-SAME: [0xf2,0x3c,0x90,0x00,0x00,0x00,0x00,0x20]
; ENC: fmove.l #32, %fpcr
; ENC-SAME: [0xf2,0x3c,0x90,0x00,0x00,0x00,0x00,0x20]
; ENC: fmove.l #0, %fpsr
; ENC-SAME: [0xf2,0x3c,0x88,0x00,0x00,0x00,0x00,0x00]
; ENC: fmove.l #32, %fpiar
; ENC-SAME: [0xf2,0x3c,0x84,0x00,0x00,0x00,0x00,0x20]
; ENC: fmove.l %d0, %fpcr
; ENC-SAME: [0xf2,0x00,0x90,0x00]
; ENC: fmove.l %fpsr, %d1
; ENC-SAME: [0xf2,0x01,0xa8,0x00]

; DIS: fmove.l #32, %fpcr
; DIS-NEXT: 8: {{.*}} fmove.l #32, %fpcr
; DIS-NEXT: 10: {{.*}} fmove.l #0, %fpsr
; DIS-NEXT: 18: {{.*}} fmove.l #32, %fpiar
; DIS-NEXT: 20: {{.*}} fmove.l %d0, %fpcr
; DIS-NEXT: 24: {{.*}} fmove.l %fpsr, %d1

; ROUNDTRIP: fmove.l #32, %fpcr
; ROUNDTRIP-SAME: [0xf2,0x3c,0x90,0x00,0x00,0x00,0x00,0x20]
; ROUNDTRIP: fmove.l #32, %fpcr
; ROUNDTRIP-SAME: [0xf2,0x3c,0x90,0x00,0x00,0x00,0x00,0x20]
; ROUNDTRIP: fmove.l #0, %fpsr
; ROUNDTRIP-SAME: [0xf2,0x3c,0x88,0x00,0x00,0x00,0x00,0x00]
; ROUNDTRIP: fmove.l #32, %fpiar
; ROUNDTRIP-SAME: [0xf2,0x3c,0x84,0x00,0x00,0x00,0x00,0x20]
; ROUNDTRIP: fmove.l %d0, %fpcr
; ROUNDTRIP-SAME: [0xf2,0x00,0x90,0x00]
; ROUNDTRIP: fmove.l %fpsr, %d1
; ROUNDTRIP-SAME: [0xf2,0x01,0xa8,0x00]

.set fpsys_imm, 0x20
fmovel #0x20,fpcr
fmovel #fpsys_imm,fpcr
fmovel #0,fpsr
fmovel #0x20,fpiar
fmovel %d0,fpcr
fmovel fpsr,%d1
