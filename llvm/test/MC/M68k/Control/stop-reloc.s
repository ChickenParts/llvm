; RUN: echo 'stop #external_sr' | llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 -filetype=obj -o - | llvm-readobj -r - | FileCheck %s --check-prefix=MACHO
; RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 -filetype=obj %s -o - | llvm-readobj -r - | FileCheck %s
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC

; An unresolved SR value uses the existing 16-bit immediate relocation.
; ENC: stop #external_sr
; ENC-SAME: encoding: [0x4e,0x72,A,A]
stop #external_sr

; CHECK: Relocations [
; CHECK:   0x2 R_68K_16 external_sr 0x0

; MACHO: 0x2 0 1 1 GENERIC_RELOC_VANILLA 0 external_sr
