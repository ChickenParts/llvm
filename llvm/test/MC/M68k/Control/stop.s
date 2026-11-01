# RUN: llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68000 -filetype=obj %s -o %t.o
# RUN: llvm-readobj --sections --section-data %t.o | FileCheck %s --check-prefix=DATA
# RUN: llvm-objdump --mcpu=M68000 -d %t.o | FileCheck %s --check-prefix=DIS

# STOP loads the full immediate word into SR and is present on M68000 and later.
# Signed and unsigned 16-bit constants both use the same 16-bit field.
stop #0
# ENC: encoding: [0x4e,0x72,0x00,0x00]
stop #-32768
# ENC: encoding: [0x4e,0x72,0x80,0x00]
stop #32767
# ENC: encoding: [0x4e,0x72,0x7f,0xff]
stop #32768
# ENC: encoding: [0x4e,0x72,0x80,0x00]
stop #65535
# ENC: encoding: [0x4e,0x72,0xff,0xff]

# Absolute forward expressions are range-checked and encoded after resolution.
stop #late_signed
# ENC: stop #late_signed
# ENC-SAME: encoding: [0x4e,0x72,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: late_signed, kind: fixup_M68k_Immediate16
stop #late_unsigned
# ENC: stop #late_unsigned
# ENC-SAME: encoding: [0x4e,0x72,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 2, value: late_unsigned, kind: fixup_M68k_Immediate16
.set late_signed, -1
.set late_unsigned, 32768

# DATA: 0000: 4E720000 4E728000 4E727FFF 4E728000
# DATA: 0010: 4E72FFFF 4E72FFFF 4E728000
# DIS: stop #0
