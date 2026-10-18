; RUN: not llvm-mc -triple=m68k -mcpu=M68000 -show-encoding %s 2>&1 | FileCheck %s
fnegx fp0
; CHECK: error: instruction requires
