# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym BSWAP=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym XADD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym CMPXCHG=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym INVLPG=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym INVD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym WBINVD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym CPUID=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym ALL_486=1 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=i486 -filetype=obj -o /dev/null --defsym ALL_486=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym RDPMC=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym SYSENTER=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym SYSEXIT=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym SYSCALL=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym SYSRET=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s

# ERR486: error: instruction requires: 80486 or later
# ERRPOST: error: instruction requires: a processor newer than the modeled Pentium floor

.text
.ifdef BSWAP
bswapl %eax
.endif
.ifdef XADD
xaddw %ax, %bx
.endif
.ifdef CMPXCHG
cmpxchgw %ax, %bx
.endif
.ifdef INVLPG
invlpg (%bx)
.endif
.ifdef INVD
invd
.endif
.ifdef WBINVD
wbinvd
.endif
.ifdef CPUID
cpuid
.endif

.ifdef ALL_486
bswapl %eax
xaddw %ax, %bx
cmpxchgw %ax, %bx
invlpg (%bx)
invd
wbinvd
cpuid
rsm
.endif

.ifdef RDPMC
rdpmc
.endif
.ifdef SYSENTER
sysenter
.endif
.ifdef SYSEXIT
sysexit
.endif
.ifdef SYSCALL
syscall
.endif
.ifdef SYSRET
sysret
.endif
