# RUN: llvm-mc -triple=ia16-none-elf -mcpu=pentium-mmx --show-encoding %s | FileCheck %s --check-prefix=MMX
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=pentium_mmx --show-encoding %s | FileCheck %s --check-prefix=MMX
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=i586 -filetype=null %s 2>&1 | FileCheck %s --check-prefix=NO-MMX

# MMX: movq (%bx), %mm0
# MMX: paddw 8(%bx,%si), %mm0
# MMX: pmaddwd %mm1, %mm0
# MMX: movq %mm0, 16(%bp,%di)
# MMX: emms
# NO-MMX: error: instruction requires:
# NO-MMX-SAME: MMX

.text
movq (%bx), %mm0
paddw 8(%bx,%si), %mm0
pmaddwd %mm1, %mm0
movq %mm0, 16(%bp,%di)
emms
