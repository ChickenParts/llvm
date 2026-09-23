; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs -filetype=obj < %s -o %t
; A PHI copy is inserted between the comparison and branch under pressure.
; Copies and allocator spills/reloads must not change the comparison flags.
; CHECK-LABEL: pressure_select:
; CHECK: insv{{.*}}$0, $32, -{{[0-9]+}}(%fp)
; CHECK: cmpl
; CHECK-NEXT: insv
; CHECK-NEXT: bgeq
; CHECK-NEXT: jmp
; CHECK: insv{{[[:space:]]+}}-{{[0-9]+}}(%fp), $0, $32,
target triple = "vax-unknown-elf"
define i32 @pressure_select(ptr %p, i32 %condition) {
entry:
  %p0 = getelementptr i32, ptr %p, i32 0
  %v0 = load volatile i32, ptr %p0
  %p1 = getelementptr i32, ptr %p, i32 1
  %v1 = load volatile i32, ptr %p1
  %p2 = getelementptr i32, ptr %p, i32 2
  %v2 = load volatile i32, ptr %p2
  %p3 = getelementptr i32, ptr %p, i32 3
  %v3 = load volatile i32, ptr %p3
  %p4 = getelementptr i32, ptr %p, i32 4
  %v4 = load volatile i32, ptr %p4
  %p5 = getelementptr i32, ptr %p, i32 5
  %v5 = load volatile i32, ptr %p5
  %p6 = getelementptr i32, ptr %p, i32 6
  %v6 = load volatile i32, ptr %p6
  %p7 = getelementptr i32, ptr %p, i32 7
  %v7 = load volatile i32, ptr %p7
  %p8 = getelementptr i32, ptr %p, i32 8
  %v8 = load volatile i32, ptr %p8
  %p9 = getelementptr i32, ptr %p, i32 9
  %v9 = load volatile i32, ptr %p9
  %p10 = getelementptr i32, ptr %p, i32 10
  %v10 = load volatile i32, ptr %p10
  %p11 = getelementptr i32, ptr %p, i32 11
  %v11 = load volatile i32, ptr %p11
  %p12 = getelementptr i32, ptr %p, i32 12
  %v12 = load volatile i32, ptr %p12
  %p13 = getelementptr i32, ptr %p, i32 13
  %v13 = load volatile i32, ptr %p13
  %p14 = getelementptr i32, ptr %p, i32 14
  %v14 = load volatile i32, ptr %p14
  %p15 = getelementptr i32, ptr %p, i32 15
  %v15 = load volatile i32, ptr %p15
  %cmp = icmp slt i32 %condition, 0
  %picked = select i1 %cmp, i32 %v0, i32 %v1
  %sum0 = add i32 %picked, %v0
  %sum1 = add i32 %sum0, %v1
  %sum2 = add i32 %sum1, %v2
  %sum3 = add i32 %sum2, %v3
  %sum4 = add i32 %sum3, %v4
  %sum5 = add i32 %sum4, %v5
  %sum6 = add i32 %sum5, %v6
  %sum7 = add i32 %sum6, %v7
  %sum8 = add i32 %sum7, %v8
  %sum9 = add i32 %sum8, %v9
  %sum10 = add i32 %sum9, %v10
  %sum11 = add i32 %sum10, %v11
  %sum12 = add i32 %sum11, %v12
  %sum13 = add i32 %sum12, %v13
  %sum14 = add i32 %sum13, %v14
  %sum15 = add i32 %sum14, %v15
  ret i32 %sum15
}
