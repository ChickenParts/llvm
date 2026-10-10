; RUN: llvm-mc -triple=m68k -mcpu=M68060 -show-encoding %s | FileCheck %s

; M68060 implements the 32-bit dividend pair form natively. Its manual lists
; the 64-bit dividend form as unimplemented, so that form is tested only on
; M68020/M68040 in MxDivLongPair.s.
; CHECK: divsl.l %d3, %d0:%d1
; CHECK-SAME: encoding: [0x4c,0x43,0x18,0x00]
divsl.l %d3, %d0:%d1
