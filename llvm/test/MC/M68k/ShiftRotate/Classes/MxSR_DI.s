; RUN: llvm-mc -triple=m68k -show-encoding %s | FileCheck %s

; CHECK:      lsl.b  #1, %d1
; CHECK-SAME: encoding: [0xe3,0x09]
lsl.b	#1, %d1
; CHECK:      lsl.l  #1, %d1
; CHECK-SAME: encoding: [0xe3,0x89]
lsl.l	#1, %d1
; CHECK:      lsr.b  #1, %d1
; CHECK-SAME: encoding: [0xe2,0x09]
lsr.b	#1, %d1
; CHECK:      lsr.l  #1, %d1
; CHECK-SAME: encoding: [0xe2,0x89]
lsr.l	#1, %d1
; CHECK:      asr.b  #1, %d1
; CHECK-SAME: encoding: [0xe2,0x01]
asr.b	#1, %d1
; CHECK:      asr.l  #1, %d1
; CHECK-SAME: encoding: [0xe2,0x81]
asr.l	#1, %d1
; CHECK:      rol.b  #1, %d1
; CHECK-SAME: encoding: [0xe3,0x19]
rol.b	#1, %d1
; CHECK:      rol.l  #1, %d1
; CHECK-SAME: encoding: [0xe3,0x99]
rol.l	#1, %d1
; CHECK:      ror.b  #1, %d1
; CHECK-SAME: encoding: [0xe2,0x19]
ror.b	#1, %d1
; CHECK:      ror.l  #1, %d1
; CHECK-SAME: encoding: [0xe2,0x99]
ror.l	#1, %d1
; CHECK:      ror.l  #2, %d1
; CHECK-SAME: encoding: [0xe4,0x99]
ror.l	#2, %d1
; CHECK:      ror.l  #3, %d1
; CHECK-SAME: encoding: [0xe6,0x99]
ror.l	#3, %d1
; CHECK:      ror.l  #4, %d1
; CHECK-SAME: encoding: [0xe8,0x99]
ror.l	#4, %d1
; CHECK:      ror.l  #5, %d1
; CHECK-SAME: encoding: [0xea,0x99]
ror.l	#5, %d1
; CHECK:      ror.l  #6, %d1
; CHECK-SAME: encoding: [0xec,0x99]
ror.l	#6, %d1
; CHECK:      ror.l  #7, %d1
; CHECK-SAME: encoding: [0xee,0x99]
ror.l	#7, %d1
; CHECK:      ror.l  #8, %d1
; CHECK-SAME: encoding: [0xe0,0x99]
ror.l	#8, %d1
; Immediate count eight occupies the zero count field for every operation and
; operand size. Keep these assembler encodings stable while decoding the field.
; CHECK:      lsl.b  #8, %d0
; CHECK-SAME: encoding: [0xe1,0x08]
lsl.b #8, %d0
; CHECK:      lsl.w  #8, %d1
; CHECK-SAME: encoding: [0xe1,0x49]
lsl.w #8, %d1
; CHECK:      lsl.l  #8, %d2
; CHECK-SAME: encoding: [0xe1,0x8a]
lsl.l #8, %d2
; CHECK:      lsr.b  #8, %d3
; CHECK-SAME: encoding: [0xe0,0x0b]
lsr.b #8, %d3
; CHECK:      lsr.w  #8, %d4
; CHECK-SAME: encoding: [0xe0,0x4c]
lsr.w #8, %d4
; CHECK:      lsr.l  #8, %d5
; CHECK-SAME: encoding: [0xe0,0x8d]
lsr.l #8, %d5
; CHECK:      asr.b  #8, %d6
; CHECK-SAME: encoding: [0xe0,0x06]
asr.b #8, %d6
; CHECK:      asr.w  #8, %d7
; CHECK-SAME: encoding: [0xe0,0x47]
asr.w #8, %d7
; CHECK:      asr.l  #8, %d0
; CHECK-SAME: encoding: [0xe0,0x80]
asr.l #8, %d0
; CHECK:      rol.b  #8, %d1
; CHECK-SAME: encoding: [0xe1,0x19]
rol.b #8, %d1
; CHECK:      rol.w  #8, %d2
; CHECK-SAME: encoding: [0xe1,0x5a]
rol.w #8, %d2
; CHECK:      rol.l  #8, %d3
; CHECK-SAME: encoding: [0xe1,0x9b]
rol.l #8, %d3
; CHECK:      ror.b  #8, %d4
; CHECK-SAME: encoding: [0xe0,0x1c]
ror.b #8, %d4
; CHECK:      ror.w  #8, %d5
; CHECK-SAME: encoding: [0xe0,0x5d]
ror.w #8, %d5
; CHECK:      ror.l  #8, %d6
; CHECK-SAME: encoding: [0xe0,0x9e]
ror.l #8, %d6
