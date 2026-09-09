# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym UD2=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym UD1=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym RDTSCP=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym SWAPGS=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym WRMSRNS=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym RDPKRU=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym CLAC=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym GETSEC=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym XSTORE=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym MULTIBYTE_NOP=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym INCSSPD=1 %s 2>&1 | FileCheck %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym WRSSD=1 %s 2>&1 | FileCheck %s

# CHECK: error: instruction requires: a processor newer than the modeled Pentium MMX floor

.text
.ifdef UD2
ud2
.endif
.ifdef UD1
ud1w %bx, %ax
.endif
.ifdef RDTSCP
rdtscp
.endif
.ifdef SWAPGS
swapgs
.endif
.ifdef WRMSRNS
wrmsrns
.endif
.ifdef RDPKRU
rdpkru
.endif
.ifdef CLAC
clac
.endif
.ifdef GETSEC
getsec
.endif
.ifdef XSTORE
xstore
.endif
.ifdef MULTIBYTE_NOP
nopw (%bx)
.endif
.ifdef INCSSPD
incsspd %eax
.endif
.ifdef WRSSD
wrssd %eax, (%bx)
.endif
