# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym BASE_MMX=1 %s 2>&1 | FileCheck %s --check-prefix=ERRMMX
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=pentium-mmx -filetype=obj -o /dev/null --defsym BASE_MMX=1 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=pentium_mmx -filetype=obj -o /dev/null --defsym BASE_MMX=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium-mmx -filetype=obj -o /dev/null --defsym MMX2=1 %s 2>&1 | FileCheck %s --check-prefix=ERRMMX2

# ERRMMX: error: instruction requires: {{mmx|Pentium MMX or later}}
# ERRMMX2: error: instruction requires: {{sse|a processor newer than the modeled Pentium floor}}

.text
.ifdef BASE_MMX
paddb %mm1, %mm0
pmaddwd %mm1, %mm0
psllw $3, %mm0
packsswb %mm1, %mm0
movq %mm0, %mm1
emms
.endif

.ifdef MMX2
pavgb %mm1, %mm0
.endif
