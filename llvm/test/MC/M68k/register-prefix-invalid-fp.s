# RUN: not llvm-mc -triple=m68k -mcpu=M68040 -mattr=+isa-68881 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR
# RUN: not llvm-mc -triple=m68k -mcpu=M68040 -mattr=+isa-68881 \
# RUN:   -show-encoding %s 2>&1 | FileCheck %s --check-prefix=ERR

# Invalid explicit register spellings are diagnosed instead of asserting.
# ERR-COUNT-2: error:
.text
move.l %fp8,%d0
move.l %fpbogus,%d1
