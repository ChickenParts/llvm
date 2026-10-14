; RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
; RUN:   -mattr=+isa-68881 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 \
; RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 | \
; RUN:   FileCheck %s --check-prefix=NOFPU
; RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
; RUN:   -mattr=+isa-68881 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU

; The original Sun spelling selects FINT's double-precision memory format.
; ENC: fint.d (4,%sp), %fp0
; ENC-SAME: encoding: [0xf2,0x2f,0x54,0x01,0x00,0x04]
; NOFPU: instruction requires a CPU feature not currently enabled
; CPU: instruction requires a CPU feature not currently enabled
fintd sp@(4+0),fp0
