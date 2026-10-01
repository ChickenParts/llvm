; RUN: llc -mtriple=m68k-unknown-linux-gnu -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK
; RUN: llc -mtriple=m68k-unknown-linux-gnu -O1 -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK
; RUN: llc -mtriple=m68k-unknown-linux-gnu -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK
; RUN: llc -mtriple=m68k-unknown-linux-gnu -O0 -frame-pointer=all -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK-FP

define void @store_zero_to_indexed_stack_slot(i32 %index) {
entry:
  %slots = alloca [128 x i32], align 4
  %bounded = and i32 %index, 127
  %slot = getelementptr inbounds [128 x i32], ptr %slots, i32 0, i32 %bounded
  store volatile i32 0, ptr %slot, align 4
  ret void
}

define i32 @store_and_load_indexed_stack_slot(i32 %index, i32 %value) {
entry:
  %slots = alloca [128 x i32], align 4
  %bounded = and i32 %index, 126
  %element = getelementptr inbounds [128 x i32], ptr %slots, i32 0, i32 %bounded
  %slot = getelementptr inbounds i32, ptr %element, i32 1
  store volatile i32 %value, ptr %slot, align 4
  %result = load volatile i32, ptr %slot, align 4
  ret i32 %result
}

; Keep the scaled GEP index in the effective address of the stack store.
; CHECK-LABEL: store_zero_to_indexed_stack_slot:
; CHECK:       and.l #127, %d[[ZERO_INDEX:[0-7]]]
; CHECK:       lsl.l #2, %d[[ZERO_INDEX]]
; CHECK:       lea (0,%sp), %a[[ZERO_BASE:[0-6]]]
; CHECK:       clr.l (0,%a[[ZERO_BASE]],%d[[ZERO_INDEX]])

; A nonzero GEP displacement must be materialized once, and both the store and
; load must keep using the same indexed effective address.
; CHECK-LABEL: store_and_load_indexed_stack_slot:
; CHECK:       and.l #126, %d[[VALUE_INDEX:[0-7]]]
; CHECK:       lsl.l #2, %d[[VALUE_INDEX]]
; CHECK:       lea (4,%sp), %a[[VALUE_BASE:[0-6]]]
; CHECK:       move.l {{.*}}, (0,%a[[VALUE_BASE]],%d[[VALUE_INDEX]])
; CHECK:       move.l (0,%a[[VALUE_BASE]],%d[[VALUE_INDEX]]), %d{{[0-7]}}

; With a frame pointer, a 512-byte local array has an offset beyond ARII's
; signed 8-bit displacement. LEA must materialize that offset with ARID first.
; CHECK-FP-LABEL: store_zero_to_indexed_stack_slot:
; CHECK-FP:       and.l #127, %d[[FP_ZERO_INDEX:[0-7]]]
; CHECK-FP:       lsl.l #2, %d[[FP_ZERO_INDEX]]
; CHECK-FP:       lea (-512,%a6), %a[[FP_ZERO_BASE:[0-6]]]
; CHECK-FP:       clr.l (0,%a[[FP_ZERO_BASE]],%d[[FP_ZERO_INDEX]])

; CHECK-FP-LABEL: store_and_load_indexed_stack_slot:
; CHECK-FP:       and.l #126, %d[[FP_VALUE_INDEX:[0-7]]]
; CHECK-FP:       lsl.l #2, %d[[FP_VALUE_INDEX]]
; CHECK-FP:       lea (-508,%a6), %a[[FP_VALUE_BASE:[0-6]]]
; CHECK-FP:       move.l %d{{[0-7]}}, (0,%a[[FP_VALUE_BASE]],%d[[FP_VALUE_INDEX]])
; CHECK-FP:       move.l (0,%a[[FP_VALUE_BASE]],%d[[FP_VALUE_INDEX]]), %d{{[0-7]}}
