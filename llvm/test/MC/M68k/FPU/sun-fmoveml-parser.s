# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -show-encoding %s \
# RUN:   | FileCheck %s

# The legacy FMOVEML spelling selects the native control-register form and
# enables Sun syntax for its prefixless register and memory operands.
# CHECK: fmovem.l %fpcr/%fpsr/%fpiar, (-128,%a6) | encoding: [0xf2,0x2e,0xbc,0x00,0xff,0x80]
fmoveml fpcr/fpsr/fpi,a6@(-192 +64)
# CHECK: fmovem.l (-128,%a6), %fpcr/%fpsr/%fpiar | encoding: [0xf2,0x2e,0x9c,0x00,0xff,0x80]
FMOVEML a6@(-192 +64),fpcr/fpsr/fpi

# Prefixes remain accepted, and the following statement starts as its own
# instruction after the legacy operand list.
# CHECK: fmovem.l %fpcr/%fpsr/%fpiar, (8,%a0) | encoding: [0xf2,0x28,0xbc,0x00,0x00,0x08]
fmoveml %fpcr/%fpsr/%fpiar, 8(%a0)
# CHECK: fmovem.x %fp0-%fp7, -(%sp) | encoding: [0xf2,0x27,0xe0,0xff]
fmovemx %fp0-%fp7,sp@-
