; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 \
; RUN:   | FileCheck %s --check-prefix=NOFPU
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -mattr=+isa-68881 \
; RUN:   -show-encoding %s | FileCheck %s --check-prefix=FPU
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -mattr=+isa-68881 \
; RUN:   -filetype=obj %s -o %t.o
; RUN: llvm-objdump -d --mcpu=M68000 %t.o \
; RUN:   | FileCheck %s --check-prefix=NOFPU-DIS

; FBcc.L is available with the 68881 on a 68000 CPU, without enabling the
; unrelated generic 68020 long-branch feature.
; NOFPU-COUNT-2: error: instruction requires a CPU feature not currently enabled
; FPU: fbge.w $4
; FPU-SAME: encoding: [0xf2,0x93,0x00,0x04]
; FPU: fbge.l $4
; FPU-SAME: encoding: [0xf2,0xd3,0x00,0x00,0x00,0x04]
; NOFPU-DIS: 0: f2 93 <unknown>
; NOFPU-DIS: 4: f2 d3 <unknown>

fbge.w 4
fbge.l 4
