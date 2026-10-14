; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t
; RUN: llvm-readobj --relocations --sections --section-data %t | FileCheck %s --check-prefixes=OBJ,OBJ-M68000
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-readobj --relocations --sections --section-data %t | FileCheck %s --check-prefixes=OBJ,OBJ-M68020

; Sun jump conditions retain the normal relaxable branch form for local targets.
; ENC: bvs .Llocal
; ENC-SAME: encoding: [0x69,A]
JVS .Llocal
nop
.Llocal:

; The complete condition is checked before the trailing s size suffix.
; ENC: bcc $1
; ENC-SAME: encoding: [0x64,0x01]
JCC $1
; ENC: bcs $1
; ENC-SAME: encoding: [0x65,0x01]
JCS $1
; ENC: beq $1
; ENC-SAME: encoding: [0x67,0x01]
JEQ $1
; ENC: bge $1
; ENC-SAME: encoding: [0x6c,0x01]
JGE $1
; ENC: bgt $1
; ENC-SAME: encoding: [0x6e,0x01]
JGT $1
; ENC: bhi $1
; ENC-SAME: encoding: [0x62,0x01]
JHI $1
; ENC: ble $1
; ENC-SAME: encoding: [0x6f,0x01]
JLE $1
; ENC: bls $1
; ENC-SAME: encoding: [0x63,0x01]
JLS $1
; ENC: blt $1
; ENC-SAME: encoding: [0x6d,0x01]
JLT $1
; ENC: bmi $1
; ENC-SAME: encoding: [0x6b,0x01]
JMI $1
; ENC: bne $1
; ENC-SAME: encoding: [0x66,0x01]
JNE $1
; ENC: bpl $1
; ENC-SAME: encoding: [0x6a,0x01]
JPL $1
; ENC: bvc $1
; ENC-SAME: encoding: [0x68,0x01]
JVC $1
; ENC: bvs $1
; ENC-SAME: encoding: [0x69,0x01]
JVS $1

; The three aliases with a complete condition ending in s also accept symbols.
; ENC: bvs external_vs
; ENC-SAME: encoding: [0x69,A]
jvs external_vs
; ENC: bcs external_cs
; ENC-SAME: encoding: [0x65,A]
jcs external_cs
; ENC: bls external_ls
; ENC-SAME: encoding: [0x63,A]
jls external_ls

; A trailing s on the complete Sun mnemonic is the historical relaxable alias.
; Explicit canonical .s and .b suffixes still force an 8-bit displacement.
; ENC: bvs external_legacy_vs
; ENC-SAME: encoding: [0x69,A]
jvss external_legacy_vs
; ENC: bcs external_legacy_cs
; ENC-SAME: encoding: [0x65,A]
jcss external_legacy_cs
; ENC: bls external_legacy_ls
; ENC-SAME: encoding: [0x63,A]
jlss external_legacy_ls
; ENC: bvs.s external_short_s
; ENC-SAME: encoding: [0x69,A]
bvs.s external_short_s
; ENC: bvs.b external_short_b
; ENC-SAME: encoding: [0x69,A]
bvs.b external_short_b

; OBJ: 0000: 69024E71
; OBJ-M68000: R_68K_PC16 external_vs
; OBJ-M68000: R_68K_PC16 external_cs
; OBJ-M68000: R_68K_PC16 external_ls
; OBJ-M68000: R_68K_PC16 external_legacy_vs
; OBJ-M68000: R_68K_PC16 external_legacy_cs
; OBJ-M68000: R_68K_PC16 external_legacy_ls
; OBJ-M68000: R_68K_PC8 external_short_s
; OBJ-M68000: R_68K_PC8 external_short_b
; OBJ-M68020: R_68K_PC32 external_vs
; OBJ-M68020: R_68K_PC32 external_cs
; OBJ-M68020: R_68K_PC32 external_ls
; OBJ-M68020: R_68K_PC32 external_legacy_vs
; OBJ-M68020: R_68K_PC32 external_legacy_cs
; OBJ-M68020: R_68K_PC32 external_legacy_ls
; OBJ-M68020: R_68K_PC8 external_short_s
; OBJ-M68020: R_68K_PC8 external_short_b
