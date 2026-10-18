# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t
# RUN: llvm-objdump --mcpu=M68040 -d %t | FileCheck %s --check-prefix=DIS
# RUN: llvm-objdump --mcpu=M68000 -d --no-show-raw-insn %t \
# RUN:   | sed -n '/Disassembly/,$p' \
# RUN:   | FileCheck %s --check-prefix=NOFPU --implicit-check-not=fmovem
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.elf
# RUN: llvm-readobj -r %t.elf | FileCheck %s --check-prefix=RELOC

# FMOVEM.X permits control EAs in both directions, postincrement sources, and
# predecrement destinations. Control and postincrement masks map FP0 to bit 7;
# predecrement maps FP0 to bit 0, as specified by Motorola's M68000 Family PRM
# §§5-84–5-87. Static transfer EAs remain MC-only.
#
# ENC: fmovem.x (%a0), %fp0
# ENC-SAME: encoding: [0xf2,0x10,0xd0,0x80]
# DIS: fmovem.x (%a0), %fp0
fmovemx a0@,fp0-fp0

# ENC: fmovem.x %fp0, (%a0)
# ENC-SAME: encoding: [0xf2,0x10,0xf0,0x80]
# DIS: fmovem.x %fp0, (%a0)
fmovemx fp0-fp0,a0@

# ENC: fmovem.x (%a0)+, %fp0
# ENC-SAME: encoding: [0xf2,0x18,0xd0,0x80]
# DIS: fmovem.x (%a0)+, %fp0
fmovemx a0@+,fp0-fp0

# ENC: fmovem.x %fp0, -(%a0)
# ENC-SAME: encoding: [0xf2,0x20,0xe0,0x01]
# DIS: fmovem.x %fp0, -(%a0)
fmovemx fp0-fp0,a0@-

# The absolute address width is independent of the X transfer format. Both
# directions carry the static mask before the address extension and retain the
# symbol addend in the relocation field.
# ENC: fmovem.x _fmovem_x_word+2:w, %fp1
# ENC-SAME: encoding: [0xf2,0x38,0xd0,0x40,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fmovem_x_word+2, kind: FK_Data_2
# DIS: fmovem.x $2:w, %fp1
fmovemx _fmovem_x_word+2:w,fp1-fp1

# ENC: fmovem.x _fmovem_x_long+4:l, %fp2
# ENC-SAME: encoding: [0xf2,0x39,0xd0,0x20,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fmovem_x_long+4, kind: FK_Data_4
# DIS: fmovem.x $4:l, %fp2
fmovemx _fmovem_x_long+4:l,fp2-fp2

# ENC: fmovem.x %fp3, _fmovem_x_word+6:w
# ENC-SAME: encoding: [0xf2,0x38,0xf0,0x10,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fmovem_x_word+6, kind: FK_Data_2
# DIS: fmovem.x %fp3, $6:w
fmovemx fp3-fp3,_fmovem_x_word+6:w

# ENC: fmovem.x %fp4, _fmovem_x_long+8:l
# ENC-SAME: encoding: [0xf2,0x39,0xf0,0x08,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fmovem_x_long+8, kind: FK_Data_4
# DIS: fmovem.x %fp4, $8:l
fmovemx fp4-fp4,_fmovem_x_long+8:l

# Both object formats retain the 16-bit and 32-bit symbolic address fields.
# RELOC-DAG: R_68K_16 _fmovem_x_word 0x2
# RELOC-DAG: R_68K_16 _fmovem_x_word 0x6
# RELOC-DAG: R_68K_32 _fmovem_x_long 0x4
# RELOC-DAG: R_68K_32 _fmovem_x_long 0x8

# The object keeps the same instruction bytes when disassembled without an
# FPU; those words must not be identified as FMOVEM.
# NOFPU: Disassembly of section __TEXT,__text:
# NOFPU: <__text>:

.globl _fmovem_x_word, _fmovem_x_long
