# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# This slice only adds integer-long absolute-long memory sources to FPn. Other
# absolute-memory source formats, absolute stores, unqualified small constants
# (which select abs.W), and values outside the 32-bit absolute-long range stay
# outside this form.
# ERR-COUNT-6: error:
fmove.s _fpu_version,fp0
fmove.d _fpu_version,fp0
fmove.x _fpu_version,fp0
fmove.l fp0,_fpu_version
fmovel 5,fp2
fmovel 0x100000000:l,fp0
