// RUN: split-file %s %t
// RUN: llvm-mc -triple=ia16-pc-msdos -mcpu=i386 -filetype=obj %t/wrap.s -o %t.386.o
// RUN: llvm-objdump --triple=ia16-pc-msdos -d --start-address=0 --stop-address=3 %t.386.o | FileCheck %s --check-prefix=FORWARD
// RUN: llvm-objdump --triple=ia16-pc-msdos -d --start-address=0x8003 %t.386.o | FileCheck %s --check-prefixes=BACKWARD,I386
// RUN: llvm-mc -triple=ia16-pc-msdos -mcpu=8086 -filetype=obj %t/wrap.s -o %t.86.o
// RUN: llvm-objdump --triple=ia16-pc-msdos -d --start-address=0x8003 %t.86.o | FileCheck %s --check-prefixes=BACKWARD,I8086
// RUN: llvm-mc -triple=ia16-pc-msdos -mcpu=8086 -filetype=obj %t/boundary.s -o %t.boundary.o
// RUN: llvm-objdump --triple=ia16-pc-msdos -d --start-address=0xfffd %t.boundary.o | FileCheck %s --check-prefix=BOUNDARY
// RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/wrap.s -o %t.obj
// RUN: not llvm-mc -triple=ia16-pc-msdos -mcpu=i386 -filetype=obj %t/overflow.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=OVERFLOW
// RUN: not llvm-mc -triple=ia16-pc-msdos -mcpu=8086 -filetype=obj %t/short.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=SHORT

// BOUNDARY: fffd: e8 00 00
// FORWARD: 0: e8 00 80
// BACKWARD: 8003: e8 fa 7f
// BACKWARD-NEXT: 8006: e9 f7 7f
// I386-NEXT: 8009: 0f 85 f3 7f
// I8086-NEXT: 8009: 74 03
// I8086-NEXT: 800b: e9 f2 7f

//--- wrap.s
.text
early:
  callw late
  .space 0x8000, 0x90
late:
  callw early
  jmp early
  jne early

//--- boundary.s
.text
start:
  .space 0xfffd, 0x90
  callw start

// OVERFLOW: error: value of 65536 is too large for field of 2 bytes
//--- overflow.s
.text
  callw beyond_segment
  .space 0x10000
beyond_segment:

// SHORT: error: value of 128 is too large for field of 1 byte
//--- short.s
.text
  loop beyond_short
  .space 128
beyond_short:
