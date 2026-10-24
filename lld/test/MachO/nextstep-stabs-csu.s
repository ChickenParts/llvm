# REQUIRES: m68k
# RUN: llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t.o
# RUN: ld64.lld -arch m68k -r -o %t.partial.o %t.o
# RUN: llvm-readobj --symbols %t.partial.o | FileCheck %s
# RUN: ld64.lld -arch m68k -static -e _main -o %t.exe %t.partial.o
# RUN: llvm-readobj --symbols %t.exe | FileCheck %s
# RUN: ld64.lld -arch m68k -static -S -e _main -o %t.stripped %t.o
# RUN: llvm-readobj --symbols %t.stripped | FileCheck %s --check-prefix=STRIPPED

# Neither constant-valued record is an address. Even after final linking it
# retains NO_SECT/value zero instead of becoming the address of _NXArgc.
# CHECK: Name: int:t1=r1;-2147483648;2147483647;
# CHECK-NEXT: Type: SymDebugTable (0x80)
# CHECK-NEXT: Section:  (0x0)
# CHECK: Value: 0x0
# CHECK: Name: NXArgc:G1
# CHECK-NEXT: Type: SymDebugTable (0x20)
# CHECK-NEXT: Section:  (0x0)
# CHECK: Value: 0x0
# STRIPPED-NOT: SymDebugTable
# STRIPPED: Name: _main
# STRIPPED-NOT: SymDebugTable
.stabs "int:t1=r1;-2147483648;2147483647;",128,0,0,0
.stabs "NXArgc:G1",32,0,3,0
.text
.globl _main
_main:
rts
.data
.globl _NXArgc
_NXArgc:
.long 0
