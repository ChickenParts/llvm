# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym BSWAP=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym XADD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym CMPXCHG=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym INVLPG=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym INVD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym WBINVD=1 %s 2>&1 | FileCheck --check-prefix=ERR486 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym ALL_486=1 %s

# ERR486: error: instruction requires: 80486 or later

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

.ifdef ALL_486
bswapl %eax
xaddw %ax, %bx
cmpxchgw %ax, %bx
invlpg (%bx)
invd
wbinvd
.endif
