# RUN: not llvm-mc -triple=i386-- -mcpu=i386 --show-encoding %s 2>&1 | FileCheck %s --check-prefix=I386
# RUN: llvm-mc -triple=i386-- -mcpu=i486 --show-encoding %s | FileCheck %s --check-prefix=I486
# RUN: not llvm-mc -triple=i386-- -mcpu=i486 -mattr=-bswap --show-encoding %s 2>&1 | FileCheck %s --check-prefix=DISABLE
# RUN: llvm-mc -triple=i386-- -mcpu=i386 -mattr=+bswap --show-encoding %s | FileCheck %s --check-prefix=ENABLE
# RUN: llvm-mc -triple=i386-- --show-encoding %s | FileCheck %s --check-prefix=DEFAULT

# I386: error: instruction requires: 80486 or later
# I486: bswapl %eax
# I486: encoding: [0x0f,0xc8]
# DISABLE: error: instruction requires: 80486 or later
# ENABLE: bswapl %eax
# ENABLE: encoding: [0x0f,0xc8]
# DEFAULT: bswapl %eax
# DEFAULT: encoding: [0x0f,0xc8]
bswapl %eax
