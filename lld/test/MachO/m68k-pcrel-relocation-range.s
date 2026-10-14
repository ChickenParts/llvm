# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/pc8-fit.s -o /dev/null
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/pc8-negative-fit.s -o /dev/null
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/pc8-positive-overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/pc8-negative-overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/pc8-late-overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/pc8-fit.s -o /dev/null
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/pc8-negative-fit.s -o /dev/null
# RUN: not llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/pc8-positive-overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/pc8-negative-overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/pc8-late-overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/pc16-fit.s -o /dev/null
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/pc16-negative-fit.s -o /dev/null
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/pc16-positive-overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/pc16-negative-overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68040 -filetype=obj %t/pc8-late-overflow.s -o %t/elf.o
# RUN: llvm-readobj --relocations %t/elf.o | FileCheck %s --check-prefix=ELF

# The Mach-O writer places an unresolved PC-relative addend in the relocation
# field. The linker sign-extends that field, so reject values that do not fit
# instead of truncating them or letting the backend assert. ELF stores the
# addend separately and is unaffected by this field-width constraint.

# RANGE: error: PC-relative relocation addend out of range
# ELF: R_68K_PC8 external 0x1

#--- pc8-fit.s
jmp (external+129,%pc,%d0)

#--- pc8-negative-fit.s
jmp (external-126,%pc,%d0)

#--- pc8-positive-overflow.s
jmp (external+130,%pc,%d0)

#--- pc8-negative-overflow.s
jmp (external-127,%pc,%d0)

#--- pc8-late-overflow.s
.space 300
jmp (external,%pc,%d0)

#--- pc16-fit.s
dbra %d0, external+32769

#--- pc16-negative-fit.s
.space 32766
dbra %d0, external

#--- pc16-positive-overflow.s
dbra %d0, external+32770

#--- pc16-negative-overflow.s
.space 32767
dbra %d0, external
