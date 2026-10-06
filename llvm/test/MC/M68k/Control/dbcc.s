; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -filetype=obj %s -o %t
; RUN: llvm-readobj --sections --section-data %t | FileCheck %s --check-prefix=BYTES
; RUN: llvm-objdump -d %t | FileCheck %s --check-prefix=DIS

; Motorola DBcc displacement is relative to the extension-word address, which
; is the DBcc instruction address plus two.
; ENC: dbne %d0, .Ldbne
; ENC-SAME: encoding: [0x56,0xc8,A,A]
dbne %d0, .Ldbne
.Ldbne:
  nop

; ENC: dbeq %d3, .Ldbne
; ENC-SAME: encoding: [0x57,0xcb,A,A]
dbeq %d3, .Ldbne

; DBRA is the conventional alias for DBF (condition false).
; ENC: dbf %d7, .Ldbra
; ENC-SAME: encoding: [0x51,0xcf,A,A]
dbra %d7, .Ldbra
.Ldbra:
  nop

; The object bytes resolve the forward/backward PC-relative displacements to
; +2, -4, and +2, each relative to the extension-word address.
; BYTES: 0000: 56C80002 4E7157CB FFFC51CF 00024E71
; DIS: dbne %d0, $2
; DIS: dbeq %d3, $fffc
; DIS: dbf %d7, $2
