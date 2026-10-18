; RUN: llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
; RUN:   -filetype=obj %s -o %t.o
; RUN: llvm-objdump -d --mcpu=M68000 %t.o | FileCheck %s --check-prefix=DIS

; Dedicated immediate arithmetic uses the 0000 opcode family for each width.
; CHECK: addi.w #16383, %d0
; CHECK-SAME: encoding: [0x06,0x40,0x3f,0xff]
addiw #0x3fff,d0
; CHECK: subi.b #24, %d1
; CHECK-SAME: encoding: [0x04,0x01,0x00,0x18]
subib #24,d1
; CHECK: subi.w #16381, %d0
; CHECK-SAME: encoding: [0x04,0x40,0x3f,0xfd]
subiw #0x3ffd,d0

; ADD supports absolute-long source and data-register-to-absolute destinations.
; CHECK: add.w
; CHECK-SAME: encoding: [0xd1,0x79,0x12,0x34,0x56,0x78]
addw d0,0x12345678
; CHECK: add.l
; CHECK-SAME: encoding: [0xd0,0xb9,0x12,0x34,0x56,0x78]
addl 0x12345678,d0

; Dedicated logical immediates accept absolute-long destinations. EORI also
; accepts address-register indirect memory destinations.
; CHECK: andi.l
; CHECK-SAME: encoding: [0x02,0xb9,0xfe,0x00,0x00,0x00,0x12,0x34,0x56,0x78]
andil #0xfe000000,0x12345678
; CHECK: ori.l
; CHECK-SAME: encoding: [0x00,0xb9,0x01,0x00,0x00,0x00,0x12,0x34,0x56,0x78]
oril #0x01000000,0x12345678
; CHECK: eori.l #2147483648, (%sp)
; CHECK-SAME: encoding: [0x0a,0x97,0x80,0x00,0x00,0x00]
eoril #0x80000000,sp@

; SUBQ word supports displaced alterable memory.
; CHECK: subq.w #1, (0,%a0)
; CHECK-SAME: encoding: [0x53,0x68,0x00,0x00]
subqw #1,a0@(0)

; New and existing decoder records both disassemble the emitted code.
; DIS: addi.w #16383, %d0
; DIS: subi.b #24, %d1
; DIS: subi.w #16381, %d0
; DIS: add.w %d0,
; DIS: add.l
; DIS: and.l
; DIS: or.l
; DIS: eori.l #2147483648, (%sp)
; DIS: subq.w #1, (0,%a0)
