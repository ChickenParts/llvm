; RUN: llc -mtriple=m68k-apple-classic -stop-after=finalize-isel -o - %s \
; RUN:   | FileCheck --check-prefix=MIR %s
; RUN: llc -mtriple=m68k-apple-classic -o - %s \
; RUN:   | FileCheck --check-prefix=ASM %s

%Point = type { i16, i16 }
%Rect = type { i16, i16, i16, i16 }

@sink8 = global i8 0, align 1
@sink16 = global i16 0, align 2
@sink32 = global i32 0, align 2
@sink64 = global i64 0, align 2
@sinkptr = global ptr null, align 2

declare m68k_rtdcc void @pascal_callee(i16, i32, ptr)
declare m68k_rtdcc void @pascal_byte_callee(i8)
declare m68k_rtdcc void @pascal_aggregate_callee(
    ptr byval(%Point) align 2, ptr byval(%Rect) align 2, i16)
declare m68k_rtdcc i16 @pascal_noarg_result_callee()
declare m68k_rtdcc i8 @pascal_byte_result_callee(i16)
declare m68k_rtdcc i16 @pascal_word_result_callee(i16)
declare m68k_rtdcc i32 @pascal_long_result_callee(i16)
declare m68k_rtdcc i64 @pascal_quad_result_callee(i16)
declare m68k_rtdcc ptr @pascal_pointer_result_callee(i16)

define void @caller(i16 %word, i32 %long, ptr %pointer) {
; MIR-LABEL: name: caller
; MIR: ADJCALLSTACKDOWN 10, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_callee
; MIR: ADJCALLSTACKUP 10, 10
entry:
  call m68k_rtdcc void @pascal_callee(i16 %word, i32 %long, ptr %pointer)
  ret void
}

define void @caller_byte(i8 %byte) {
; MIR-LABEL: name: caller_byte
; MIR: ADJCALLSTACKDOWN 2, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_byte_callee
; MIR: ADJCALLSTACKUP 2, 2
entry:
  call m68k_rtdcc void @pascal_byte_callee(i8 %byte)
  ret void
}

define void @caller_aggregate(ptr %point, ptr %rect, i16 %tag) {
; MIR-LABEL: name: caller_aggregate
; MIR: ADJCALLSTACKDOWN 14, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_aggregate_callee
; MIR: ADJCALLSTACKUP 14, 14
entry:
  call m68k_rtdcc void @pascal_aggregate_callee(
      ptr byval(%Point) align 2 %point,
      ptr byval(%Rect) align 2 %rect,
      i16 %tag)
  ret void
}

define i16 @caller_noarg_result() {
; MIR-LABEL: name: caller_noarg_result
; MIR: ADJCALLSTACKDOWN 2, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_noarg_result_callee
; MIR: ADJCALLSTACKUP 2, 0
entry:
  %result = call m68k_rtdcc i16 @pascal_noarg_result_callee()
  ret i16 %result
}

define i8 @caller_byte_result(i16 %word) {
; MIR-LABEL: name: caller_byte_result
; MIR: ADJCALLSTACKDOWN 4, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_byte_result_callee
; MIR: ADJCALLSTACKUP 4, 2
entry:
  %result = call m68k_rtdcc i8 @pascal_byte_result_callee(i16 %word)
  ret i8 %result
}

define i16 @caller_word_result(i16 %word) {
; MIR-LABEL: name: caller_word_result
; MIR: ADJCALLSTACKDOWN 4, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_word_result_callee
; MIR: ADJCALLSTACKUP 4, 2
entry:
  %result = call m68k_rtdcc i16 @pascal_word_result_callee(i16 %word)
  ret i16 %result
}

define i32 @caller_long_result(i16 %word) {
; MIR-LABEL: name: caller_long_result
; MIR: ADJCALLSTACKDOWN 6, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_long_result_callee
; MIR: ADJCALLSTACKUP 6, 2
entry:
  %result = call m68k_rtdcc i32 @pascal_long_result_callee(i16 %word)
  ret i32 %result
}

define void @caller_quad_result(i16 %word) {
; MIR-LABEL: name: caller_quad_result
; MIR: ADJCALLSTACKDOWN 6, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_quad_result_callee
; MIR: ADJCALLSTACKUP 6, 2
entry:
  %result = call m68k_rtdcc i64 @pascal_quad_result_callee(i16 %word)
  store volatile i64 %result, ptr @sink64, align 2
  ret void
}

define void @caller_quad_result_indirect(ptr %procedure, i16 %word) {
entry:
  %result = call m68k_rtdcc i64 %procedure(i16 %word)
  store volatile i64 %result, ptr @sink64, align 2
  ret void
}

define ptr @caller_pointer_result(i16 %word) {
; MIR-LABEL: name: caller_pointer_result
; MIR: ADJCALLSTACKDOWN 6, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_pointer_result_callee
; MIR: ADJCALLSTACKUP 6, 2
entry:
  %result = call m68k_rtdcc ptr @pascal_pointer_result_callee(i16 %word)
  ret ptr %result
}

define m68k_rtdcc void @pascal_definition(i16 %word, i32 %long,
                                           ptr %pointer) {
; ASM-LABEL: pascal_definition:
; ASM: move.w (12,%sp)
; ASM: move.l (8,%sp)
; ASM: move.l (4,%sp)
; ASM: adda.l #10, %sp
; ASM: rts
entry:
  store volatile i16 %word, ptr @sink16, align 2
  store volatile i32 %long, ptr @sink32, align 2
  store volatile ptr %pointer, ptr @sinkptr, align 2
  ret void
}

define m68k_rtdcc void @pascal_byte_definition(i8 %byte) {
; ASM-LABEL: pascal_byte_definition:
; ASM: move.b (5,%sp)
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  store volatile i8 %byte, ptr @sink8, align 1
  ret void
}

define m68k_rtdcc void @pascal_aggregate_definition(
    ptr byval(%Point) align 2 %point,
    ptr byval(%Rect) align 2 %rect,
    i16 %tag) {
; ASM-LABEL: pascal_aggregate_definition:
; The address register used for the global stores is saved below the arguments.
; ASM: suba.l #4, %sp
; ASM: movem.l %a2, (0,%sp)
; ASM-DAG: move.w (18,%sp)
; ASM-DAG: move.w (20,%sp)
; ASM-DAG: move.w (10,%sp)
; ASM-DAG: move.w (16,%sp)
; ASM-DAG: move.w (8,%sp)
; ASM: movem.l (0,%sp), %a2
; ASM: adda.l #4, %sp
; ASM: adda.l #14, %sp
; ASM: rts
entry:
  %point_v_ptr = getelementptr inbounds %Point, ptr %point, i32 0, i32 0
  %point_h_ptr = getelementptr inbounds %Point, ptr %point, i32 0, i32 1
  %rect_top_ptr = getelementptr inbounds %Rect, ptr %rect, i32 0, i32 0
  %rect_right_ptr = getelementptr inbounds %Rect, ptr %rect, i32 0, i32 3
  %point_v = load volatile i16, ptr %point_v_ptr, align 2
  %point_h = load volatile i16, ptr %point_h_ptr, align 2
  %rect_top = load volatile i16, ptr %rect_top_ptr, align 2
  %rect_right = load volatile i16, ptr %rect_right_ptr, align 2
  store volatile i16 %point_v, ptr @sink16, align 2
  store volatile i16 %point_h, ptr @sink16, align 2
  store volatile i16 %rect_top, ptr @sink16, align 2
  store volatile i16 %rect_right, ptr @sink16, align 2
  store volatile i16 %tag, ptr @sink16, align 2
  ret void
}
define m68k_rtdcc i16 @pascal_noarg_result_definition() {
; ASM-LABEL: pascal_noarg_result_definition:
; ASM: move.w {{.*}}(4,%sp)
; ASM-NOT: adda.l
; ASM: rts
entry:
  ret i16 23
}

define m68k_rtdcc i8 @pascal_byte_result_definition(i16 %word) {
; ASM-LABEL: pascal_byte_result_definition:
; ASM: move.b {{.*}}(6,%sp)
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  %result = trunc i16 %word to i8
  ret i8 %result
}

define m68k_rtdcc i16 @pascal_word_result_definition(i16 %word) {
; ASM-LABEL: pascal_word_result_definition:
; ASM: move.w {{.*}}(6,%sp)
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  ret i16 %word
}

define m68k_rtdcc i32 @pascal_long_result_definition(i16 %word) {
; ASM-LABEL: pascal_long_result_definition:
; ASM: move.l {{.*}}(6,%sp)
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  %result = sext i16 %word to i32
  ret i32 %result
}

define m68k_rtdcc i64 @pascal_quad_result_definition(i16 %word) {
; ASM-LABEL: pascal_quad_result_definition:
; ASM: move.l (6,%sp), [[QUAD_RESULT:%a[0-6]]]
; ASM-DAG: move.l {{.*}}, ([[QUAD_RESULT]])
; ASM-DAG: move.l {{.*}}, (4,[[QUAD_RESULT]])
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  ret i64 1234605616436508552
}

define m68k_rtdcc ptr @pascal_pointer_result_definition(i16 %word) {
; ASM-LABEL: pascal_pointer_result_definition:
; ASM: move.l {{.*}}(6,%sp)
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  %result = inttoptr i32 4096 to ptr
  ret ptr %result
}
