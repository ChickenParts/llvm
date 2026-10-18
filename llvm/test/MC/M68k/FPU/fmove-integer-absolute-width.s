# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s | FileCheck %s
# These formerly unsupported cases become valid with integer EA coverage.
# CHECK: fmove.l %fp0, _fpu_version:l
# CHECK-SAME: encoding: [0xf2,0x39,0x60,0x00,A,A,A,A]
# CHECK: fixup A - offset: 4, value: _fpu_version, kind: FK_Data_4
fmove.l fp0,_fpu_version
# CHECK: fmove.l $5:w, %fp2
# CHECK-SAME: encoding: [0xf2,0x38,0x41,0x00,0x00,0x05]
fmovel 5,fp2
