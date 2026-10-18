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

# The dynamic register list is Dn[6:4] in the extension word. Its low eight
# bits are consumed by the FPU as the static mask, so reserved bits 7 and 3:0
# are zero. Predecrement uses mode 01; control and postincrement use mode 11.

# ENC: fmovem.x %d0, (-216,%a6) | encoding: [0xf2,0x2e,0xf8,0x00,0xff,0x28]
# DIS: fmovem.x %d0, (-216,%a6)
fmovemx d0,a6@(-192 -24)

# ENC: fmovem.x %d7, -(%a6) | encoding: [0xf2,0x26,0xe8,0x70]
# DIS: fmovem.x %d7, -(%a6)
fmovemx d7,a6@-

# ENC: fmovem.x (%sp)+, %d0 | encoding: [0xf2,0x1f,0xd8,0x00]
# DIS: fmovem.x (%sp)+, %d0
fmovemx a7@+,d0

# ENC: fmovem.x (-268,%a6), %d7 | encoding: [0xf2,0x2e,0xd8,0x70,0xfe,0xf4]
# DIS: fmovem.x (-268,%a6), %d7
fmovemx a6@(-192 -76),d7

# Dynamic masks precede the EA extension, preserving word/long relocations.
# ENC: fmovem.x %d7, _fmovem_dynamic_word:w | encoding: [0xf2,0x38,0xf8,0x70,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fmovem_dynamic_word, kind: FK_Data_2
# DIS: fmovem.x %d7, $0:w
fmovemx d7,_fmovem_dynamic_word:w

# ENC: fmovem.x _fmovem_dynamic_long:l, %d0 | encoding: [0xf2,0x39,0xd8,0x00,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fmovem_dynamic_long, kind: FK_Data_4
# DIS: fmovem.x $0:l, %d0
fmovemx _fmovem_dynamic_long:l,d0

# The object still carries FPU instructions when decoded without an FPU.
# NOFPU: Disassembly of section __TEXT,__text:
# NOFPU: <__text>:

# RELOC-DAG: R_68K_16 _fmovem_dynamic_word 0x0
# RELOC-DAG: R_68K_32 _fmovem_dynamic_long 0x0
.globl _fmovem_dynamic_word, _fmovem_dynamic_long
