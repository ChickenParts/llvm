# RUN: llvm-mc -triple=m68k-linux -mcpu=M68020 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations --hex-dump=.text %t | FileCheck %s --check-prefix=LONG
# RUN: llvm-mc -triple=m68k-linux -mcpu=M68000 -filetype=obj %s -o %t
# RUN: llvm-readobj --relocations --hex-dump=.text %t | FileCheck %s --check-prefix=WORD
# GNU as R_68K_GOT32O/R_68K_GOT16O are LLVM R_68K_GOTOFF32/16.
# Full-format PC-relative displacement relocations have a +2 addend.
# LONG: 0x4 R_68K_GOTOFF32 main 0x0
# LONG: 0xA R_68K_GOTOFF16 main 0x0
# LONG: 0x10 R_68K_GOTOFF32 main 0x2
# LONG: 0x16 R_68K_GOTOFF16 main 0x0
# WORD: 0x2 R_68K_GOTOFF16 main 0x0
# WORD: 0x6 R_68K_GOTOFF16 main 0x0
# WORD: 0xA R_68K_GOTOFF16 main 0x0
# WORD: 0xE R_68K_GOTOFF16 main 0x0
# LONG: 0x00000000 2f350170 00000000 2f2d0000 203b0170
# LONG: 0x00000010 00000000 203a0000
# WORD: 0x00000000 2f2d0000 2f2d0000 203a0000 203a0000
move.l main@GOT(%a5), -(%sp)
move.l main@GOT.w(%a5), -(%sp)
move.l main@GOT(%pc), %d0
move.l main@GOT.w(%pc), %d0
