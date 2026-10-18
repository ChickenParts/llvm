# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=CPU
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -mattr=-isa-68881 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=NOFPU

# Absolute-long FMOVE sources remain gated by the 68881 feature.
# CPU: error: instruction requires a CPU feature not currently enabled
# NOFPU: error: instruction requires a CPU feature not currently enabled
fmovel _fpu_version,fp0
