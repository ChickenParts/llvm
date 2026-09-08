# RUN: split-file %s %t
#
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=i486 -mattr=+cx8 \
# RUN:   -filetype=obj %t/cmpxchg8b.s -o %t.i486-cx8.o
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=i486 -mattr=+cx8 \
# RUN:   -filetype=obj %t/pentium-core.s -o /dev/null 2>&1 \
# RUN:   | FileCheck %s --check-prefix=PENTIUM
#
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -mattr=+cx8 \
# RUN:   -filetype=obj %t/cmpxchg8b.s -o /dev/null 2>&1 \
# RUN:   | FileCheck %s --check-prefix=CX8
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -mattr=+cx8 \
# RUN:   -filetype=obj %t/cmpxchg8b.s -o /dev/null 2>&1 \
# RUN:   | FileCheck %s --check-prefix=CX8
#
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=pentium -mattr=-cx8 \
# RUN:   -filetype=obj %t/pentium-core.s -o %t.pentium-no-cx8.o
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium -mattr=-cx8 \
# RUN:   -filetype=obj %t/cmpxchg8b.s -o /dev/null 2>&1 \
# RUN:   | FileCheck %s --check-prefix=CX8
#
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=pentium-mmx -mattr=-cx8 \
# RUN:   -filetype=obj %t/pentium-core.s -o %t.pentium-mmx-no-cx8.o
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=pentium-mmx -mattr=-cx8 \
# RUN:   -filetype=obj %t/cmpxchg8b.s -o /dev/null 2>&1 \
# RUN:   | FileCheck %s --check-prefix=CX8
#
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -mattr=+cx8 \
# RUN:   -filetype=obj %t/cr4.s -o /dev/null 2>&1 \
# RUN:   | FileCheck %s --check-prefix=PENTIUM

# CX8 is an independently selectable instruction capability, but it extends
# only a processor with 386 architectural state. It must not be used as a proxy
# for the complete Pentium generation floor: +cx8 on a 386/486 admits
# CMPXCHG8B only, while -cx8 on Pentium leaves RDTSC, RDMSR, WRMSR, and CR4
# available. Adding +cx8 to 8086/286 must not synthesize an impossible CPU.

# PENTIUM: error: instruction requires: Pentium or later
# CX8: error: instruction requires: CMPXCHG8B support (+cx8)

#--- cmpxchg8b.s
cmpxchg8b (%bx)

#--- pentium-core.s
rdtsc
rdmsr
wrmsr

#--- cr4.s
movl %cr4, %eax
