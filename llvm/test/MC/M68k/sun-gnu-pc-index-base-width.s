# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 -filetype=obj %s \
# RUN:   -o %t.o
# RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC
# RUN: llvm-objdump -d --mcpu=M68020 %t.o | FileCheck %s --check-prefix=DIS

# Explicit Sun base-displacement width is independent of index size/scale.
# ENC: jmp pc@(6:w,%d0:l)
# ENC-SAME: encoding: [0x4e,0xfb,0x09,0x20,0x00,0x06]
jmp pc@(6:w,d0)
# ENC: jmp pc@(6:l,%d1:w:4)
# ENC-SAME: encoding: [0x4e,0xfb,0x15,0x30,0x00,0x00,0x00,0x06]
jmp pc@(6:l,d1:w:4)
# An explicit :l must retain full format even when a brief displacement would
# otherwise fit.
# ENC: jmp pc@(6:l,%d0:l)
# ENC-SAME: encoding: [0x4e,0xfb,0x09,0x30,0x00,0x00,0x00,0x06]
jmp pc@(6:l,d0)
# ENC: move.w pc@(6:w,%d0:l:2), %d6
# ENC-SAME: encoding: [0x3c,0x3b,0x0b,0x20,0x00,0x06]
movew pc@(6:w,d0:l:2),d6
# ENC: move.w pc@(6:l,%d1:w:4), %d6
# ENC-SAME: encoding: [0x3c,0x3b,0x15,0x30,0x00,0x00,0x00,0x06]
movew pc@(6:l,d1:w:4),d6

# Explicit words accept signed displacements and unsigned 16-bit bit patterns.
# ENC: jmp pc@(65535:w,%d0:l)
# ENC-SAME: encoding: [0x4e,0xfb,0x09,0x20,0xff,0xff]
jmp pc@(65535:w,d0)
# ENC: jmp pc@(-32768:w,%d0:l)
# ENC-SAME: encoding: [0x4e,0xfb,0x09,0x20,0x80,0x00]
jmp pc@(-32768:w,d0)
# ENC: jmp pc@(4294967295:l,%d0:l)
# ENC-SAME: encoding: [0x4e,0xfb,0x09,0x30,0xff,0xff,0xff,0xff]
jmp pc@(4294967295:l,d0)

# The original GAS expression is a literal displacement. Same-section symbol
# differences are resolved as written; the assembler does not subtract PC.
# ENC: jmp pc@(pc_target-pc_base-2:w,%d0:l)
# ENC-SAME: encoding: [0x4e,0xfb,0x09,0x20,A,A]
# ENC-NEXT: fixup A - offset: 4, value: pc_target-pc_base-2, kind: fixup_M68k_SunPCIBD16
pc_base:
jmp pc@(pc_target-pc_base-2:w,d0)
nop
pc_target:

# Forward differences are checked after layout and accept either a signed
# displacement or an unsigned field bit pattern at the selected width.
word_unsigned_start:
jmp pc@(word_unsigned_end-word_unsigned_start+65529:w,d0)
word_unsigned_end:
long_unsigned_start:
jmp pc@(long_unsigned_end-long_unsigned_start+4294967287:l,d0)
long_unsigned_end:

# A default unresolved base displacement uses the full long form, but the
# explicitly word-sized index remains word-sized.
# ENC: jmp (external_default_word,%pc,%d1.W*4)
# ENC-SAME: encoding: [0x4e,0xfb,0x15,0x30,A,A,A,A]
# ENC-NEXT: fixup A - offset: 4, value: external_default_word+2, kind: FK_PCRel_4
jmp pc@(external_default_word,d1:w:4)

# NeXT GAS uses ordinary absolute-width relocations for explicit :w/:l base
# displacements. Unqualified unresolved Sun displacements remain PC-relative.
# ENC: jmp pc@(external_word:w,%d0:l)
# ENC-NEXT: fixup A - offset: 4, value: external_word, kind: fixup_M68k_SunPCIBD16
jmp pc@(external_word:w,d0)
# An unresolved ELF RELA addend remains in the relocation entry rather than
# the field, so its value is not constrained by the object-file placeholder.
# ENC: jmp pc@(external_word_addend+65536:w,%d0:l)
# ENC-NEXT: fixup A - offset: 4, value: external_word_addend+65536, kind: fixup_M68k_SunPCIBD16
jmp pc@(external_word_addend+65536:w,d0)
# ENC: jmp pc@(external_long:l,%d1:w:4)
# ENC-NEXT: fixup A - offset: 4, value: external_long, kind: fixup_M68k_SunPCIBD32
jmp pc@(external_long:l,d1:w:4)
# ENC: move.w pc@(external_word_move:w,%d0:l:2), %d6
# ENC-NEXT: fixup A - offset: 4, value: external_word_move, kind: fixup_M68k_SunPCIBD16
movew pc@(external_word_move:w,d0:l:2),d6
# ENC: move.w pc@(external_long_move:l,%d1:w:4), %d6
# ENC-NEXT: fixup A - offset: 4, value: external_long_move, kind: fixup_M68k_SunPCIBD32
movew pc@(external_long_move:l,d1:w:4),d6

# RELOC: R_68K_PC32 external_default_word 0x2
# RELOC: R_68K_16 external_word 0x0
# RELOC: R_68K_16 external_word_addend 0x10000
# RELOC: R_68K_32 external_long 0x0
# RELOC: R_68K_16 external_word_move 0x0
# RELOC: R_68K_32 external_long_move 0x0

# Full-word base displacement has a distinct encoding, so disassembly can
# preserve that width. Full-long shares bytes with the canonical form.
# DIS: jmp pc@(6:w,%d0:l)
# DIS: move.w pc@(6:w,%d0:l:2), %d6
# DIS: <pc_base>:
# DIS-NEXT: {{.*}}4e fb 09 20 00 06 jmp pc@(6:w,%d0:l)
