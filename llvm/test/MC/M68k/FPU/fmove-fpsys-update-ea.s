# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t
# RUN: llvm-objdump --mcpu=M68040 -d %t | FileCheck %s --check-prefix=DIS
# RUN: llvm-objdump --mcpu=M68000 -d --no-show-raw-insn %t \
# RUN:   | sed -n '/Disassembly/,$p' \
# RUN:   | FileCheck %s --check-prefix=NOFPU --implicit-check-not=fmove

# Scalar FMOVE.L transfers to and from FPCR/FPSR/FPIAR use the 32-bit control
# register format. Postincrement sources and predecrement destinations are
# legal EAs; one-register encodings must disassemble as scalar FMOVE. The
# multi-register FMOVEM forms sharing those EAs still decode through the FPU
# control fallback table.
#
# ENC: fmove.l (%sp)+, %fpcr
# ENC-SAME: encoding: [0xf2,0x1f,0x90,0x00]
# DIS: fmove.l (%sp)+, %fpcr
fmovel sp@+,fpcr

# ENC: fmove.l %fpcr, -(%sp)
# ENC-SAME: encoding: [0xf2,0x27,0xb0,0x00]
# DIS: fmove.l %fpcr, -(%sp)
fmovel fpcr,sp@-

# A multi-register mask must keep its FMOVEM identity after scalar records are
# added for the same effective-address modes.
# ENC: fmovem.l (%sp)+, %fpcr/%fpsr/%fpiar
# ENC-SAME: encoding: [0xf2,0x1f,0x9c,0x00]
# DIS: fmovem.l (%sp)+, %fpcr/%fpsr/%fpiar
fmovem.l sp@+,fpcr/fpsr/fpiar

# ENC: fmovem.l %fpcr/%fpsr/%fpiar, -(%sp)
# ENC-SAME: encoding: [0xf2,0x27,0xbc,0x00]
# DIS: fmovem.l %fpcr/%fpsr/%fpiar, -(%sp)
fmovem.l fpcr/fpsr/fpiar,sp@-

# The scalar and list transfers stay unavailable when no FPU feature is
# enabled. Object bytes are retained but cannot be disassembled as FPU ops.
# NOFPU: Disassembly of section __TEXT,__text:
# NOFPU: <__text>:
