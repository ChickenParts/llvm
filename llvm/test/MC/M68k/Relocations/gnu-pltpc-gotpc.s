# RUN: llvm-mc -triple=m68k-linux -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations %t | FileCheck %s --check-prefix=LONG
# RUN: llvm-mc -triple=m68k-linux -mcpu=M68000 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations %t | FileCheck %s --check-prefix=WORD

# GNU as emits these widths and PC-relative addends.
# LONG: 0x2 R_68K_PLT32 foo 0x0
# WORD: 0x2 R_68K_PLT16 foo 0x0
jbsr foo@PLTPC
# LONG: 0xA R_68K_GOTPCREL32 _GLOBAL_OFFSET_TABLE_ 0x2
# WORD: 0x6 R_68K_GOTPCREL16 _GLOBAL_OFFSET_TABLE_ 0x0
lea (_GLOBAL_OFFSET_TABLE_@GOTPC,%pc),%a0
