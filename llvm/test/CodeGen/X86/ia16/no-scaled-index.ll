; Regression test for the second 16-bit ModRM unencodable form caught
; by the encoder hard-fail: `[reg*scale]` (index without base) and
; `[base + reg*scale]` with scale > 1.  Neither is encodable in 16-bit
; (no SIB byte → no scaling, no index-only form).
;
; Reproducer: a u32 array indexed by a 16-bit variable would lower to
;     movw arr(,%di,4), %ax     ; index*4, no base — UNENCODABLE
; The matchAddress fix decomposes scaled index by emitting an explicit
; SHL on the index register before using it as the base of a single-
; register load.

; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -filetype=obj < %s -o %t.o
; RUN: llvm-objdump --triple=ia16-none-elf -d %t.o | FileCheck %s --check-prefix=OBJECT

@arr = local_unnamed_addr global [32 x i32] zeroinitializer, align 2

define i32 @add_pair(i16 zeroext %i, i16 zeroext %j) {
entry:
  %p1 = getelementptr inbounds [4 x i8], ptr @arr, i16 %i
  %v1 = load i32, ptr %p1, align 2
  %p2 = getelementptr inbounds [4 x i8], ptr @arr, i16 %j
  %v2 = load i32, ptr %p2, align 2
  %sum = add i32 %v2, %v1
  ret i32 %sum
}

; CHECK-LABEL: add_pair:
; The `arr(,%reg,4)` scaled-index form is unencodable; we must see an
; explicit SHL of the index, then a single-register address.
; CHECK: movb	$2, %cl
; CHECK-NEXT: shlw	%cl, %bx
; CHECK-NEXT: shlw	%cl, %si
; CHECK-NOT: arr({{[^,]*}},%{{[a-z]+}},
; The final loads use single-reg addressing on the SHL'd reg.
; CHECK: movw arr+2(%si), %dx
; CHECK-NEXT: movw arr(%si), %ax
; CHECK-NEXT: addw arr(%bx), %ax
; CHECK-NEXT: adcw arr+2(%bx), %dx

; OBJECT: d3 e3{{.*}}shlw %cl, %bx
; OBJECT-NEXT: {{.*}} d3 e6{{.*}}shlw %cl, %si
