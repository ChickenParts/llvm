# RUN: llvm-mc -triple=ia16-none-elf -mcpu=pentium -show-encoding --defsym ALL_P5=1 %s | FileCheck %s --check-prefix=BYTES
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym WRMSR=1 %s 2>&1 | FileCheck %s --check-prefix=ERRP5
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym RDTSC=1 %s 2>&1 | FileCheck %s --check-prefix=ERRP5
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym RDMSR=1 %s 2>&1 | FileCheck %s --check-prefix=ERRP5
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym CMPXCHG8B=1 %s 2>&1 | FileCheck %s --check-prefix=ERRCX8
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80486 -filetype=obj -o /dev/null --defsym CR4=1 %s 2>&1 | FileCheck %s --check-prefix=ERRP5
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=i586 -filetype=obj -o /dev/null --defsym ALL_P5=1 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=pentium -filetype=obj -o /dev/null --defsym ALL_P5=1 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80586 -filetype=obj -o /dev/null --defsym ALL_P5=1 %s

# ERRCX8: error: instruction requires: CMPXCHG8B support (+cx8)
# ERRP5: error: instruction requires: Pentium or later

.text
.ifdef WRMSR
wrmsr
.endif
.ifdef RDTSC
rdtsc
.endif
.ifdef RDMSR
rdmsr
.endif
.ifdef CMPXCHG8B
cmpxchg8b (%bx)
.endif
.ifdef CR4
movl %cr4, %eax
.endif

.ifdef ALL_P5
wrmsr
rdtsc
rdmsr
cmpxchg8b (%bx)
movl %cr4, %eax
.endif

# BYTES: wrmsr {{.*}}encoding: [0x0f,0x30]
# BYTES: rdtsc {{.*}}encoding: [0x0f,0x31]
# BYTES: rdmsr {{.*}}encoding: [0x0f,0x32]
# BYTES: cmpxchg8b {{.*}}encoding: [0x0f,0xc7,0x0f]
# BYTES: movl {{.*}}encoding: [0x0f,0x20,0xe0]
