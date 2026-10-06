; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-objdump --mcpu=M68020 -d %t | FileCheck %s --check-prefix=DIS

; M68000 Family PRM, MOVEC: SFC=0, DFC=1, CACR=2. The extension word
; contains the general-register class and number in bits 15:12, followed by
; the 12-bit control-register number. SFC/DFC are available from M68010;
; CACR is available from M68020.
; CHECK: movec %sfc, %d3
; CHECK-SAME: encoding: [0x4e,0x7a,0x30,0x00]
movec %sfc, %d3
; CHECK: movec %d3, %sfc
; CHECK-SAME: encoding: [0x4e,0x7b,0x30,0x00]
movec %d3, %sfc
; CHECK: movec %sfc, %a4
; CHECK-SAME: encoding: [0x4e,0x7a,0xc0,0x00]
movec %sfc, %a4
; CHECK: movec %a4, %sfc
; CHECK-SAME: encoding: [0x4e,0x7b,0xc0,0x00]
movec %a4, %sfc

; CHECK: movec %dfc, %d3
; CHECK-SAME: encoding: [0x4e,0x7a,0x30,0x01]
movec %dfc, %d3
; CHECK: movec %d3, %dfc
; CHECK-SAME: encoding: [0x4e,0x7b,0x30,0x01]
movec %d3, %dfc
; CHECK: movec %dfc, %a4
; CHECK-SAME: encoding: [0x4e,0x7a,0xc0,0x01]
movec %dfc, %a4
; CHECK: movec %a4, %dfc
; CHECK-SAME: encoding: [0x4e,0x7b,0xc0,0x01]
movec %a4, %dfc

; CHECK: movec %cacr, %d3
; CHECK-SAME: encoding: [0x4e,0x7a,0x30,0x02]
movec %cacr, %d3
; CHECK: movec %d3, %cacr
; CHECK-SAME: encoding: [0x4e,0x7b,0x30,0x02]
movec %d3, %cacr
; CHECK: movec %cacr, %a4
; CHECK-SAME: encoding: [0x4e,0x7a,0xc0,0x02]
movec %cacr, %a4
; CHECK: movec %a4, %cacr
; CHECK-SAME: encoding: [0x4e,0x7b,0xc0,0x02]
movec %a4, %cacr

; The shared decoder preserves the existing VBR spelling and 12-bit number.
; CHECK: movec %vbr, %d3
; CHECK-SAME: encoding: [0x4e,0x7a,0x38,0x01]
movec %vbr, %d3
; CHECK: movec %d3, %vbr
; CHECK-SAME: encoding: [0x4e,0x7b,0x38,0x01]
movec %d3, %vbr

; DIS: movec %sfc, %d3
; DIS: movec %d3, %sfc
; DIS: movec %sfc, %a4
; DIS: movec %a4, %sfc
; DIS: movec %dfc, %d3
; DIS: movec %d3, %dfc
; DIS: movec %dfc, %a4
; DIS: movec %a4, %dfc
; DIS: movec %cacr, %d3
; DIS: movec %d3, %cacr
; DIS: movec %cacr, %a4
; DIS: movec %a4, %cacr
; DIS: movec %vbr, %d3
; DIS: movec %d3, %vbr
