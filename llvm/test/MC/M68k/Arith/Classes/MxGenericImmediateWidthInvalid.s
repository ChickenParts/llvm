# RUN: not llvm-mc -triple=m68k-next-nextstep -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# Values outside both the signed and unsigned field ranges must be rejected
# instead of silently truncating to the encoded immediate width.
# ERR-COUNT-11: error:
move.b #-129,%d0
move.b #256,%d1
add.w #-32769,%d2
sub.w #65536,%d3
add.l #-2147483649,%d4
sub.l #4294967296,%d5
moveq #256,%d6
link.w %a2,#65536
link.l %a1,#4294967296
eor.b #256,%d6
eor.l #-2147483649,%d7
