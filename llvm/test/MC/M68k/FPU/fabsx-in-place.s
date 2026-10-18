# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d --mcpu=M68040 %t.o | FileCheck %s --check-prefix=DIS
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68000 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s 2>&1 \
# RUN:   | FileCheck %s --check-prefix=NOFPU
# RUN: llvm-objdump -d --no-show-raw-insn --mcpu=M68000 %t.o \
# RUN:   | sed -n '/Disassembly of section/,$p' \
# RUN:   | FileCheck %s --check-prefix=NOFPU-DIS --implicit-check-not=fabs

# The PRM documents FABS.X FPm,FPn and the in-place FABS.X FPn form. The
# original NeXT `fabsx` spelling must preserve distinct explicit registers and
# duplicate the register for the one-operand form.

# ENC: fabs.x %fp3, %fp2
# ENC-SAME: encoding: [0xf2,0x00,0x0d,0x18]
fabs.x %fp3,%fp2

# ENC: fabs.x %fp3, %fp2
# ENC-SAME: encoding: [0xf2,0x00,0x0d,0x18]
fabsx fp3,fp2

# ENC: fabs.x %fp5, %fp5
# ENC-SAME: encoding: [0xf2,0x00,0x16,0x98]
fabsx fp5

# ENC: fabs.x %fp0, %fp0
# ENC-SAME: encoding: [0xf2,0x00,0x00,0x18]
fabsx fp0

# DIS: fabs.x %fp3, %fp2
# DIS-NEXT: 4: {{.*}} fabs.x %fp3, %fp2
# DIS-NEXT: 8: {{.*}} fabs.x %fp5, %fp5
# DIS-NEXT: c: {{.*}} fabs.x %fp0, %fp0

# NOFPU: error: instruction requires a CPU feature not currently enabled

# NOFPU-DIS: 0: {{.*}}<unknown>
