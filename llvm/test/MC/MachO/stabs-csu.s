# REQUIRES: m68k-registered-target
# RUN: llvm-mc -triple=m68k-next-nextstep -filetype=obj %s -o %t.o
# RUN: llvm-readobj --symbols %t.o | FileCheck %s

# Original CSU type definitions and global declarations are constant-valued
# metadata, not addresses inferred from names embedded in the debug strings.
# CHECK: Name: int:t1=r1;-2147483648;2147483647;
# CHECK-NEXT: Type: SymDebugTable (0x80)
# CHECK-NEXT: Section:  (0x0)
# CHECK: Value: 0x0
# CHECK: Name: environ:G16=*17=*2
# CHECK-NEXT: Type: SymDebugTable (0x20)
# CHECK-NEXT: Section:  (0x0)
# CHECK: Value: 0x0
# CHECK: Name: NXArgc:G1
# CHECK-NEXT: Type: SymDebugTable (0x20)
# CHECK-NEXT: Section:  (0x0)
# CHECK: Value: 0x0
.stabs "int:t1=r1;-2147483648;2147483647;",128,0,0,0
.stabs "environ:G16=*17=*2",32,0,4,0
.stabs "NXArgc:G1",32,0,3,0
.data
.globl _environ, _NXArgc
_environ:
.long 0
_NXArgc:
.long 0
