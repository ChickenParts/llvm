# REQUIRES: vax
# RUN: llvm-mc -triple=vax -filetype=obj %s -o %t.o
# RUN: ld.lld --image-base=0 -Ttext=0x1000 -e start --defsym=d8=0x1081 --defsym=d16=0x9004 --defsym=d32=0x8000100b %t.o -o %t.max
# RUN: llvm-readobj -x .text %t.max | FileCheck %s --check-prefix=MAX
# RUN: ld.lld --image-base=0 -Ttext=0x80001000 -e start --defsym=d8=0x80000f82 --defsym=d16=0x7fff9005 --defsym=d32=0x100c %t.o -o %t.min
# RUN: llvm-readobj -x .text %t.min | FileCheck %s --check-prefix=MIN
# RUN: not ld.lld --image-base=0 -Ttext=0x1000 -e start --defsym=d8=0x1082 --defsym=d16=0x9005 --defsym=d32=0x8000100c %t.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=HIGH
# RUN: not ld.lld --image-base=0 -Ttext=0x80001000 -e start --defsym=d8=0x80000f81 --defsym=d16=0x7fff9004 --defsym=d32=0x100b %t.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=LOW
# RUN: ld.lld --image-base=0 -Ttext=0x1000 -e start --defsym=d8=0x1081 --defsym=d16=0x9004 --defsym=d32=0x8000100c %t.o -o %t.wrap-high
# RUN: llvm-readobj -x .text %t.wrap-high | FileCheck %s --check-prefix=WRAP-HIGH
# RUN: ld.lld --image-base=0 -Ttext=0x80001000 -e start --defsym=d8=0x80000f82 --defsym=d16=0x7fff9005 --defsym=d32=0x100b %t.o -o %t.wrap-low
# RUN: llvm-readobj -x .text %t.wrap-low | FileCheck %s --check-prefix=WRAP-LOW

# GNU VAX ELF computes S+A-(P+field width), not S+A-P. Check exact bytes
# and both signed boundaries; mnemonic-only disassembly misses this bug.
# Full-width PC32 wraps at the signed boundary, matching GNU ld.
# WRAP-HIGH: 117f31ff 7ffb00ef 00000080
# WRAP-LOW: 11803100 80fb00ef ffffff7f
# MAX: 117f31ff 7ffb00ef ffffff7f
# MIN: 11803100 80fb00ef 00000080
# HIGH-DAG: R_VAX_PC8 out of range: 128
# HIGH-DAG: R_VAX_PC16 out of range: 32768
# LOW-DAG: R_VAX_PC8 out of range: -129
# LOW-DAG: R_VAX_PC16 out of range: -32769

.text
.globl start
start:
brb d8
brw d16
calls $0, d32
