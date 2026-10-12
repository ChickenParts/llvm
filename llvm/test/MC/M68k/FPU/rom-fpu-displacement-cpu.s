; RUN: not llvm-mc -triple=m68k -mcpu=M68020 -show-encoding < %s 2>&1 | FileCheck %s

; These valid displacement forms require an enabled 68881-compatible FPU.
; CHECK-COUNT-5: instruction requires a CPU feature not currently enabled
fmovem.x %fp2-%fp7, 68(%a0)
fmovem.x 68(%a0), %fp2-%fp7
fmovem.l %fpcr/%fpsr/%fpiar, 140(%a0)
fmovem.l 140(%a0), %fpcr/%fpsr/%fpiar
fint.d 4(%sp), %fp0
