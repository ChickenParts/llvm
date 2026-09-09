; RUN: split-file %s %t
; RUN: opt -passes=verify -disable-output %t/valid.ll
; RUN: not opt -passes=verify -disable-output %t/ds.ll 2>&1 | FileCheck %s
; RUN: not opt -passes=verify -disable-output %t/size.ll 2>&1 | FileCheck %s
; CHECK: IA16 interrupt frame requires one six-byte byref SS pointer

;--- valid.ll
target triple = "ia16-pc-msdos"
define x86_intrcc void @frame(ptr addrspace(2) byref([3 x i16]) %f) { ret void }
;--- ds.ll
target triple = "ia16-pc-msdos"
define x86_intrcc void @frame(ptr byref([3 x i16]) %f) { ret void }
;--- size.ll
target triple = "ia16-pc-msdos"
define x86_intrcc void @frame(ptr addrspace(2) byref([4 x i16]) %f) { ret void }
