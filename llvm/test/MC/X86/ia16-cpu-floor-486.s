# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym BSWAP=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym XADD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym CMPXCHG=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym INVLPG=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym INVD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym WBINVD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym READ_CR4=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym WRITE_CR4=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym ALL_486=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym CPUID=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym RDTSC=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym RDMSR=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym SYSENTER=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym SYSCALL=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym RSM=1 %s 2>&1 | FileCheck --check-prefix=ERRPOST %s

# ERR486: error: instruction requires: 80486 or later
# ERRPOST: error: instruction requires: a processor newer than 80486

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
.ifdef READ_CR4
movl %cr4, %eax
.endif
.ifdef WRITE_CR4
movl %eax, %cr4
.endif

.ifdef ALL_486
bswapl %eax
xaddw %ax, %bx
cmpxchgw %ax, %bx
invlpg (%bx)
invd
wbinvd
movl %cr4, %eax
movl %eax, %cr4
.endif

.ifdef CPUID
cpuid
.endif
.ifdef RDTSC
rdtsc
.endif
.ifdef RDMSR
rdmsr
.endif
.ifdef SYSENTER
sysenter
.endif
.ifdef SYSCALL
syscall
.endif
.ifdef RSM
rsm
.endif
