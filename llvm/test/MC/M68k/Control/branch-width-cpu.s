; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t
; RUN: llvm-readobj --relocations --sections --section-data %t | FileCheck %s --check-prefixes=COMMON,CPU16
; RUN: llvm-mc -triple=m68k -mcpu=M68010 -filetype=obj %s -o %t
; RUN: llvm-readobj --relocations --sections --section-data %t | FileCheck %s --check-prefixes=COMMON,CPU16
; RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %s -o %t
; RUN: llvm-readobj --relocations --sections --section-data %t | FileCheck %s --check-prefixes=COMMON,CPU32

; In-range local byte and word displacements remain correctly encoded.
; COMMON: 0000: 67024E71 66000082
beq .Lbyte
nop
.Lbyte:
bne .Lword
.space 128
.Lword:

; All relaxable branch families stop at word width on M68000/M68010.
; CPU16-DAG: R_68K_PC16 external_bra
; CPU16-DAG: R_68K_PC16 external_bsr
; CPU16-DAG: R_68K_PC16 external_cc
; CPU16-DAG: R_68K_PC16 external_cs
; CPU16-DAG: R_68K_PC16 external_eq
; CPU16-DAG: R_68K_PC16 external_ge
; CPU16-DAG: R_68K_PC16 external_gt
; CPU16-DAG: R_68K_PC16 external_hi
; CPU16-DAG: R_68K_PC16 external_le
; CPU16-DAG: R_68K_PC16 external_ls
; CPU16-DAG: R_68K_PC16 external_lt
; CPU16-DAG: R_68K_PC16 external_mi
; CPU16-DAG: R_68K_PC16 external_ne
; CPU16-DAG: R_68K_PC16 external_pl
; CPU16-DAG: R_68K_PC16 external_vc
; CPU16-DAG: R_68K_PC16 external_vs
; CPU32-DAG: R_68K_PC32 external_bra
; CPU32-DAG: R_68K_PC32 external_bsr
; CPU32-DAG: R_68K_PC32 external_cc
; CPU32-DAG: R_68K_PC32 external_cs
; CPU32-DAG: R_68K_PC32 external_eq
; CPU32-DAG: R_68K_PC32 external_ge
; CPU32-DAG: R_68K_PC32 external_gt
; CPU32-DAG: R_68K_PC32 external_hi
; CPU32-DAG: R_68K_PC32 external_le
; CPU32-DAG: R_68K_PC32 external_ls
; CPU32-DAG: R_68K_PC32 external_lt
; CPU32-DAG: R_68K_PC32 external_mi
; CPU32-DAG: R_68K_PC32 external_ne
; CPU32-DAG: R_68K_PC32 external_pl
; CPU32-DAG: R_68K_PC32 external_vc
; CPU32-DAG: R_68K_PC32 external_vs
bra external_bra
bsr external_bsr
bcc external_cc
bcs external_cs
beq external_eq
bge external_ge
bgt external_gt
bhi external_hi
ble external_le
bls external_ls
blt external_lt
bmi external_mi
bne external_ne
bpl external_pl
bvc external_vc
bvs external_vs
