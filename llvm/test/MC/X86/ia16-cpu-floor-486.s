# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym BSWAP=1 %s 2>&1 | FileCheck %s --check-prefix=ERR486
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym CMPXCHG=1 %s 2>&1 | FileCheck %s --check-prefix=ERR486
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym XADD=1 %s 2>&1 | FileCheck %s --check-prefix=ERR486
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym INVD=1 %s 2>&1 | FileCheck %s --check-prefix=ERR486
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym WBINVD=1 %s 2>&1 | FileCheck %s --check-prefix=ERR486
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym INVLPG=1 %s 2>&1 | FileCheck %s --check-prefix=ERR486
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym CR4=1 %s 2>&1 | FileCheck %s --check-prefix=ERR486
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym ALL_486=1 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=i486 -filetype=obj -o /dev/null --defsym ALL_486=1 %s

# ERR486: error: instruction requires: 80486 or later

.text
.ifdef BSWAP
bswapl %eax
.endif
.ifdef CMPXCHG
cmpxchgw %cx, %bx
.endif
.ifdef XADD
xaddw %cx, %bx
.endif
.ifdef INVD
invd
.endif
.ifdef WBINVD
wbinvd
.endif
.ifdef INVLPG
invlpg (%bx)
.endif
.ifdef CR4
movl %cr4, %eax
.endif

.ifdef ALL_486
bswapl %eax
cmpxchgw %cx, %bx
xaddw %cx, %bx
invd
wbinvd
invlpg (%bx)
movl %cr4, %eax
.endif
