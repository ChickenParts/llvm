# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=pentium-mmx -filetype=obj %t/original.s -o %t/hyphen.o
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=pentium_mmx -filetype=obj %t/original.s -o %t/underscore.o
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=i586 -mattr=+mmx -filetype=obj %t/original.s -o %t/feature.o
# RUN: llvm-objdump -d %t/hyphen.o | FileCheck %s --check-prefix=ORIGINAL
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=i586 -filetype=obj %t/original.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=NO-MMX
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium-mmx -mattr=+sse -filetype=obj %t/pshufw.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ABOVE
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium-mmx -mattr=+sse2 -filetype=obj %t/paddq.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ABOVE
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium-mmx -mattr=+ssse3 -filetype=obj %t/pabsb.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ABOVE

# The final encoder, not only the assembler matcher, enforces the modeled
# generation ceiling. Admit the original Pentium MMX opcode set, including
# memory forms and EMMS, while rejecting later MMX/SSE-family extensions even
# when their ordinary TableGen feature predicates are enabled explicitly.

# ORIGINAL: movq
# ORIGINAL: movq
# ORIGINAL: paddw
# ORIGINAL: psubusb
# ORIGINAL: pmaddwd
# ORIGINAL: psllq
# ORIGINAL: pcmpeqd
# ORIGINAL: emms

# NO-MMX: error: instruction requires: Pentium MMX or later
# ABOVE: error: instruction requires: a processor newer than the modeled Pentium MMX floor

#--- original.s
movq (%bx), %mm0
movq %mm0, (%bx)
paddw %mm1, %mm0
psubusb %mm1, %mm0
pmaddwd %mm1, %mm0
psllq $3, %mm0
pcmpeqd %mm1, %mm0
emms

#--- pshufw.s
pshufw $0, %mm0, %mm1

#--- paddq.s
paddq %mm1, %mm0

#--- pabsb.s
pabsb %mm0, %mm1
