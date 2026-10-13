; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o - | llvm-objdump -d --mcpu=M68000 - | FileCheck %s --check-prefix=DIS

; Word multiply takes an unsuffixed mnemonic. Its word effective-address forms,
; like register and immediate forms, are available on the original M68000.
; ENC: muls (-26, %a6), %d1
; ENC-SAME: encoding: [0xc3,0xee,0xff,0xe6]
muls (-26,%a6),%d1
; ENC: mulu (-26, %a6), %d2
; ENC-SAME: encoding: [0xc4,0xee,0xff,0xe6]
mulu (-26,%a6),%d2

; AND reads a postincrement EA into Dn. NOT accepts data-alterable memory EAs.
; ENC: and.w (%a3)+, %d0
; ENC-SAME: encoding: [0xc0,0x5b]
and.w (%a3)+,%d0
; ENC: not.l (-26, %a6)
; ENC-SAME: encoding: [0x46,0xae,0xff,0xe6]
not.l (-26,%a6)

; DIS: c3 ee ff e6{{.*}}muls{{.*}}(-26, %a6), %d1
; DIS: c4 ee ff e6{{.*}}mulu{{.*}}(-26, %a6), %d2
; DIS: c0 5b{{.*}}and.w{{.*}}(%a3)+, %d0
; DIS: 46 ae ff e6{{.*}}not.l{{.*}}(-26, %a6)
