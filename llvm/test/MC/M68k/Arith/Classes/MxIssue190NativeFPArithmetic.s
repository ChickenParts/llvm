; RUN: llvm-mc -triple=m68k -mcpu=M68040 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -m68k-register-prefix-optional \
; RUN:   -filetype=obj %s -o %t.o
; RUN: llvm-objdump -d --mcpu=M68040 %t.o | FileCheck %s --check-prefix=DIS

; FCMP's byte integer source is padded to a word in the immediate EA field.
; CHECK: fcmp.b #-1, %fp0
; CHECK-SAME: encoding: [0xf2,0x3c,0x58,0x38,0x00,0xff]
fcmpb #-1,fp0

; FABS.X accepts the indirect EA encoding as a source.
; CHECK: fabs.x (%a0), %fp0
; CHECK-SAME: encoding: [0xf2,0x10,0x48,0x18]
fabsx a0@,fp0

; DIS: fcmp.b #255, %fp0
; DIS: fabs.x (%a0), %fp0
