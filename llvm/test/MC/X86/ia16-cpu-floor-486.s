# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym BSWAP=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym XADD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym CMPXCHG=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym INVLPG=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym INVD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym WBINVD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym CPUID=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym ALL_486=1 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=i486 -filetype=obj -o /dev/null --defsym ALL_486=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym READ_CR4=1 %s 2>&1 | FileCheck --check-prefix=ERRP5 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym WRITE_CR4=1 %s 2>&1 | FileCheck --check-prefix=ERRP5 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym READ_CR1=1 %s 2>&1 | FileCheck --check-prefix=ERRREG %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym WRITE_CR5=1 %s 2>&1 | FileCheck --check-prefix=ERRREG %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym RDPMC=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym SYSENTER=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym SYSEXIT=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym SYSCALL=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym SYSRET=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s

# ERR486: error: instruction requires: 80486 or later
# ERRP5: error: instruction requires: Pentium or later
# ERRPOST: error: instruction requires: a processor newer than the modeled Pentium MMX floor
# ERRREG: error: instruction requires: a defined IA-16 control or debug register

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
.ifdef READ_CR4
movl %cr4, %eax
.endif
.ifdef WRITE_CR4
movl %eax, %cr4
.endif
.ifdef READ_CR1
movl %cr1, %eax
.endif
.ifdef WRITE_CR5
movl %eax, %cr5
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
movl %cr0, %eax
movl %eax, %cr3
movl %dr4, %eax
movl %eax, %dr5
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
