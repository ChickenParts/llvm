; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=CPU
; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -mattr=-isa-68881 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=NOFPU

; Both transfers require an enabled 68881-compatible FPU.
; CPU-COUNT-3: error: instruction requires a CPU feature not currently enabled
; NOFPU-COUNT-3: error: instruction requires a CPU feature not currently enabled
fmovel #0x20, fpcr
fmovel #0, fpsr
fmovel #0x20, fpiar
