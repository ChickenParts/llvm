# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# S/D/X absolute-memory FMOVE forms are supported. The integer-long slice still
# only accepts absolute-long memory sources; stores, unqualified small
# constants (which select abs.W), and values outside the 32-bit absolute-long
# range stay outside this form.
# ERR-COUNT-3: error:
fmove.l fp0,_fpu_version
fmovel 5,fp2
fmovel 0x100000000:l,fp0
