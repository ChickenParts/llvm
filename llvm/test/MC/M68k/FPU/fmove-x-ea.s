# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -show-encoding %s \
# RUN:   | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t
# RUN: llvm-objdump -s --section=__text %t \
# RUN:   | FileCheck %s --check-prefix=NOFPU-BYTES
# RUN: llvm-objdump --mcpu=M68000 -d --no-show-raw-insn %t \
# RUN:   | sed '/file format/d' \
# RUN:   | FileCheck %s --check-prefix=NOFPU-DIS --implicit-check-not=fmove
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68040 \
# RUN:   -m68k-register-prefix-optional -filetype=obj %s -o %t.elf
# RUN: llvm-readobj -r %t.elf | FileCheck %s --check-prefix=ELF
# RUN: llvm-readobj --sections --section-data --relocations --expand-relocs \
# RUN:   %t | FileCheck %s --check-prefix=MACHO
# RUN: llvm-objdump --mcpu=M68040 -d %t | FileCheck %s --check-prefix=DIS
# RUN: llvm-objdump --mcpu=M68040 -d --no-show-raw-insn %t \
# RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
# RUN:   | llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 \
# RUN:       -motorola-integers -m68k-register-prefix-optional -show-encoding \
# RUN:   | FileCheck %s --check-prefix=ROUNDTRIP

# X transfers use format 010. The memory source and destination directions
# accept data-alterable EAs; PC-relative modes are source-only and tested in
# the rejection file. These cases fill indirect, indexed, and absolute gaps.
# ENC: fmove.x (%a0), %fp0
# ENC-SAME: encoding: [0xf2,0x10,0x48,0x00]
# DIS: fmove.x (%a0), %fp0
# ROUNDTRIP: fmove.x (%a0), %fp0
# ROUNDTRIP-SAME: encoding: [0xf2,0x10,0x48,0x00]
fmove.x (%a0), %fp0

# ENC: fmove.x -(%a1), %fp1
# ENC-SAME: encoding: [0xf2,0x21,0x48,0x80]
# DIS: fmove.x -(%a1), %fp1
# ROUNDTRIP: fmove.x -(%a1), %fp1
# ROUNDTRIP-SAME: encoding: [0xf2,0x21,0x48,0x80]
fmove.x -(%a1), %fp1

# The brief indexed extension uses D3.L and an eight-bit displacement.
# ENC: fmove.x (4,%a2,%d3), %fp2
# ENC-SAME: encoding: [0xf2,0x32,0x49,0x00,0x38,0x04]
# DIS: fmove.x (4,%a2,%d3), %fp2
# ROUNDTRIP: fmove.x (4,%a2,%d3), %fp2
# ROUNDTRIP-SAME: encoding: [0xf2,0x32,0x49,0x00,0x38,0x04]
fmove.x 4(%a2,%d3), %fp2

# Absolute short and long addresses remain distinct from the 80-bit data
# format, which occupies 12 bytes in memory.
# ENC: fmove.x $1234:w, %fp3
# ENC-SAME: encoding: [0xf2,0x38,0x49,0x80,0x12,0x34]
# DIS: fmove.x $1234:w, %fp3
# ROUNDTRIP: fmove.x $1234:w, %fp3
# ROUNDTRIP-SAME: encoding: [0xf2,0x38,0x49,0x80,0x12,0x34]
fmove.x 0x1234:w, %fp3

# ENC: fmove.x $12345678:l, %fp4
# ENC-SAME: encoding: [0xf2,0x39,0x4a,0x00,0x12,0x34,0x56,0x78]
# DIS: fmove.x $12345678:l, %fp4
# ROUNDTRIP: fmove.x $12345678:l, %fp4
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x4a,0x00,0x12,0x34,0x56,0x78]
fmove.x 0x12345678:l, %fp4

# ENC: fmove.x %fp5, (%a0)
# ENC-SAME: encoding: [0xf2,0x10,0x6a,0x80]
# DIS: fmove.x %fp5, (%a0)
# ROUNDTRIP: fmove.x %fp5, (%a0)
# ROUNDTRIP-SAME: encoding: [0xf2,0x10,0x6a,0x80]
fmove.x %fp5, (%a0)

# ENC: fmove.x %fp6, (%a1)+
# ENC-SAME: encoding: [0xf2,0x19,0x6b,0x00]
# DIS: fmove.x %fp6, (%a1)+
# ROUNDTRIP: fmove.x %fp6, (%a1)+
# ROUNDTRIP-SAME: encoding: [0xf2,0x19,0x6b,0x00]
fmove.x %fp6, (%a1)+

# ENC: fmove.x %fp7, (4,%a2,%d3)
# ENC-SAME: encoding: [0xf2,0x32,0x6b,0x80,0x38,0x04]
# DIS: fmove.x %fp7, (4,%a2,%d3)
# ROUNDTRIP: fmove.x %fp7, (4,%a2,%d3)
# ROUNDTRIP-SAME: encoding: [0xf2,0x32,0x6b,0x80,0x38,0x04]
fmove.x %fp7, 4(%a2,%d3)

# ENC: fmove.x %fp0, $1234:w
# ENC-SAME: encoding: [0xf2,0x38,0x68,0x00,0x12,0x34]
# DIS: fmove.x %fp0, $1234:w
# ROUNDTRIP: fmove.x %fp0, $1234:w
# ROUNDTRIP-SAME: encoding: [0xf2,0x38,0x68,0x00,0x12,0x34]
fmove.x %fp0, 0x1234:w

# ENC: fmove.x %fp1, $12345678:l
# ENC-SAME: encoding: [0xf2,0x39,0x68,0x80,0x12,0x34,0x56,0x78]
# DIS: fmove.x %fp1, $12345678:l
# ROUNDTRIP: fmove.x %fp1, $12345678:l
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x68,0x80,0x12,0x34,0x56,0x78]
fmove.x %fp1, 0x12345678:l

# The original Sun fused spelling and operand grammar remain accepted.
# ENC: fmove.x (%a0), %fp2
# ENC-SAME: encoding: [0xf2,0x10,0x49,0x00]
# DIS: fmove.x (%a0), %fp2
# ROUNDTRIP: fmove.x (%a0), %fp2
# ROUNDTRIP-SAME: encoding: [0xf2,0x10,0x49,0x00]
fmovex a0@,fp2

# ENC: fmove.x (0,%a3,%d4), %fp3
# ENC-SAME: encoding: [0xf2,0x33,0x49,0x80,0x48,0x00]
# DIS: fmove.x (0,%a3,%d4), %fp3
# ROUNDTRIP: fmove.x (0,%a3,%d4), %fp3
# ROUNDTRIP-SAME: encoding: [0xf2,0x33,0x49,0x80,0x48,0x00]
fmovex a3@(d4),fp3

# ENC: fmove.x %fp4, (%a5)
# ENC-SAME: encoding: [0xf2,0x15,0x6a,0x00]
# DIS: fmove.x %fp4, (%a5)
# ROUNDTRIP: fmove.x %fp4, (%a5)
# ROUNDTRIP-SAME: encoding: [0xf2,0x15,0x6a,0x00]
fmovex fp4,a5@

# Absolute-width symbols use the same FPU format and direction bits as numeric
# addresses, with the relocation field following the two-word FMOVE header.
# ENC: fmove.x _fpu_x_word+2:w, %fp5
# ENC-SAME: encoding: [0xf2,0x38,0x4a,0x80,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fpu_x_word+2, kind: FK_Data_2
# DIS: fmove.x $2:w, %fp5
# ROUNDTRIP: fmove.x $2:w, %fp5
# ROUNDTRIP-SAME: encoding: [0xf2,0x38,0x4a,0x80,0x00,0x02]
fmove.x _fpu_x_word+2:w, %fp5

# ENC: fmove.x %fp6, _fpu_x_long+4:l
# ENC-SAME: encoding: [0xf2,0x39,0x6b,0x00,A,A,A,A]
# ENC-NEXT: {{.*}}fixup A - offset: 4, value: _fpu_x_long+4, kind: FK_Data_4
# DIS: fmove.x %fp6, $4:l
# ROUNDTRIP: fmove.x %fp6, $4:l
# ROUNDTRIP-SAME: encoding: [0xf2,0x39,0x6b,0x00,0x00,0x00,0x00,0x04]
fmove.x %fp6, _fpu_x_long+4:l

# ELF relocations preserve both address widths and the symbol addends.
# ELF-DAG: R_68K_16 _fpu_x_word 0x2
# ELF-DAG: R_68K_32 _fpu_x_long 0x4

# Mach-O stores the addends in the relocated address fields.
# MACHO: 0040: 4800F215 6A00F238 4A800002 F2396B00
# MACHO-NEXT: 0050: 00000004
# MACHO-DAG: Offset: 0x4A
# MACHO-DAG: Offset: 0x50
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Type: GENERIC_RELOC_VANILLA (0)
# MACHO-DAG: Length: 1
# MACHO-DAG: Length: 2
# MACHO-DAG: Symbol: _fpu_x_word
# MACHO-DAG: Symbol: _fpu_x_long

# With no FPU enabled, all object bytes are retained and no instruction is
# decoded with an FMOVE mnemonic. Other words may decode as legal instructions.
# NOFPU-BYTES: Contents of section __TEXT,__text:
# NOFPU-BYTES-NEXT: 0000 f2104800 f2214880 f2324900 3804f238
# NOFPU-BYTES-NEXT: 0010 49801234 f2394a00 12345678 f2106a80
# NOFPU-BYTES-NEXT: 0020 f2196b00 f2326b80 3804f238 68001234
# NOFPU-BYTES-NEXT: 0030 f2396880 12345678 f2104900 f2334980
# NOFPU-BYTES-NEXT: 0040 4800f215 6a00f238 4a800002 f2396b00
# NOFPU-BYTES-NEXT: 0050 00000004
# NOFPU-DIS: Disassembly of section __TEXT,__text:
# NOFPU-DIS: <__text>:

.globl _fpu_x_word, _fpu_x_long
