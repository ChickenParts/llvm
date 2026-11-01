; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -O2 < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68020 -O2 < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -O2 < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68060 -O2 < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -O1 < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -O3 < %s | FileCheck %s
;
; The mask must use X from an arithmetic subtraction. CMP sets C but leaves X
; unchanged; SUBX after CMP would depend on the incoming X bit.

define i32 @select_mask(i32 %e, i32 %fd) {
; CHECK-LABEL: select_mask:
; CHECK-NOT: cmpi.l
; CHECK: sub.l #1, {{%d[0-7]}}
; CHECK-NEXT: subx.l [[MASK:%d[0-7]]], [[MASK]]
; CHECK-NEXT: not.l [[MASK]]
; CHECK: or.l [[MASK]], %d0
  %c = icmp ne i32 %e, 0
  %r = select i1 %c, i32 -1, i32 %fd
  ret i32 %r
}

define i32 @select_inverse(i32 %e, i32 %fd) optsize {
; CHECK-LABEL: select_inverse:
; CHECK: sub.l #1, {{%d[0-7]}}
; CHECK-NEXT: subx.l [[MASK:%d[0-7]]], [[MASK]]
; CHECK: or.l [[MASK]], %d0
  %c = icmp eq i32 %e, 0
  %r = select i1 %c, i32 -1, i32 %fd
  ret i32 %r
}

define i32 @select_negate(i32 %e) {
; CHECK-LABEL: select_negate:
; CHECK: sne
  %c = icmp ne i32 %e, 0
  %r = select i1 %c, i32 -1, i32 0
  ret i32 %r
}

define i1 @compare64(i64 %a, i64 %b) {
; CHECK-LABEL: compare64:
; CHECK: sub.l {{.*}}, [[LOW:%d[0-7]]]
; CHECK-NEXT: subx.l
; CHECK-NEXT: scs
  %c = icmp ult i64 %a, %b
  ret i1 %c
}
