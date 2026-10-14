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
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/pc16-fit.s -o /dev/null
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/pc16-negative-fit.s -o /dev/null
# RUN: not llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/pc16-positive-overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/pc16-negative-overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj %t/pc32-max.s -o %t/pc32-max.o
# RUN: llvm-readobj --sections --section-data %t/pc32-max.o | FileCheck %s --check-prefix=PC32-MAX
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj %t/pc32-min.s -o %t/pc32-min.o
# RUN: llvm-readobj --sections --section-data %t/pc32-min.o | FileCheck %s --check-prefix=PC32-MIN
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj %t/pc32-over-max.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj %t/pc32-under-min.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-macho -mcpu=M68020 -filetype=obj %t/pc32-over-max.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-macho -mcpu=M68020 -filetype=obj %t/pc32-under-min.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68040 -filetype=obj %t/pc8-late-overflow.s -o %t/elf.o
# RUN: llvm-readobj --relocations %t/elf.o | FileCheck %s --check-prefix=ELF
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/late-main.s -o %t/late-main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/late-target.s -o %t/late-target.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/late-linked %t/late-target.o %t/late-main.o
# RUN: llvm-objdump --macho --section=__text --full-contents %t/late-linked | FileCheck %s --check-prefix=LATE
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/defined-positive.s -o %t/defined-positive.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/defined-positive %t/defined-positive.o
# RUN: llvm-objdump --macho --section=__text --full-contents %t/defined-positive | FileCheck %s --check-prefix=POSITIVE
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/defined-negative.s -o %t/defined-negative.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/defined-negative %t/defined-negative.o
# RUN: llvm-objdump --macho --section=__text --full-contents %t/defined-negative | FileCheck %s --check-prefix=NEGATIVE
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/defined-cross.s -o %t/defined-cross.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/defined-cross %t/defined-cross.o
# RUN: llvm-objdump --macho --section=__text --full-contents %t/defined-cross | FileCheck %s --check-prefix=CROSS
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/local-cross.s -o %t/local-cross.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/local-cross %t/local-cross.o
# RUN: llvm-objdump --macho --section=__text --full-contents %t/local-cross | FileCheck %s --check-prefix=LOCAL

# The Mach-O writer places an unresolved PC-relative addend in the relocation
# field. The linker sign-extends that field, so reject values that do not fit
# instead of truncating them or letting the backend assert. ELF stores the
# addend separately and is unaffected by this field-width constraint.

# RANGE: error: PC-relative relocation addend out of range
# RANGE-NOT: Assertion
# RANGE-NOT: PLEASE submit a bug report
# ELF: R_68K_PC8 external 0x1
# PC32-MAX: 0000: 61FF7FFF FFFF
# PC32-MIN: 0000: 61FF8000 0000
# LATE: {{.*}}4efb 08fe
# POSITIVE: {{.*}}4efb087f
# NEGATIVE: {{.*}}4efb0880
# CROSS: {{.*}}4efb0802
# LOCAL: {{.*}}4efb0802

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

#--- pc32-max.s
bsr.l external+2147483649

#--- pc32-min.s
bsr.l external-2147483646

#--- pc32-over-max.s
bsr.l external+2147483650

#--- pc32-under-min.s
bsr.l external-2147483647

#--- late-main.s
.section __TEXT,__text
.space 200
.globl _start
_start:
  jmp (external+202,%pc,%d0)

#--- late-target.s
.section __TEXT,__text
.globl external
external:
  nop

#--- defined-positive.s
.section __TEXT,__text
.globl external
external:
  nop
.space 122
.globl _start
_start:
  jmp (external+253,%pc,%d0)

#--- defined-negative.s
.section __TEXT,__text
.globl external
external:
  nop
.space 122
.globl _start
_start:
  jmp (external-2,%pc,%d0)

#--- defined-cross.s
.section __TEXT,__text
.space 124
.globl _start
_start:
  jmp (external,%pc,%d0)
.section __TEXT,__const
.globl external
external:
  .word 0

#--- local-cross.s
.section __TEXT,__text
.space 124
.globl _start
_start:
  jmp (local_target,%pc,%d0)
.section __TEXT,__const
local_target:
  .word 0
