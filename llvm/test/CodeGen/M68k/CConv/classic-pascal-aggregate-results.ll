; RUN: llc -mtriple=m68k-apple-classic -stop-after=finalize-isel -o - %s \
; RUN:   | FileCheck --check-prefix=MIR %s
; RUN: llc -mtriple=m68k-apple-classic -o - %s \
; RUN:   | FileCheck --check-prefix=ASM %s

%BytePair = type { i8, i8 }
%Point = type { i16, i16 }
%Rect = type { i16, i16, i16, i16 }

declare m68k_rtdcc void @pascal_pair_result_callee(
    ptr sret(%BytePair) align 1, i16)
declare m68k_rtdcc void @pascal_point_result_callee(
    ptr sret(%Point) align 2, i16)
declare m68k_rtdcc void @pascal_rect_result_callee(
    ptr sret(%Rect) align 2, i16)
declare m68k_rtdcc void @pascal_noarg_rect_result_callee(
    ptr sret(%Rect) align 2)

define i8 @caller_pair_result(i16 %word) {
; MIR-LABEL: name: caller_pair_result
; MIR: ADJCALLSTACKDOWN 4, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_pair_result_callee
; MIR: ADJCALLSTACKUP 4, 2
entry:
  %result = alloca %BytePair, align 1
  call m68k_rtdcc void @pascal_pair_result_callee(
      ptr sret(%BytePair) align 1 %result, i16 %word)
  %first_ptr = getelementptr inbounds %BytePair, ptr %result, i32 0, i32 0
  %first = load i8, ptr %first_ptr, align 1
  ret i8 %first
}

define i16 @caller_point_result(i16 %word) {
; MIR-LABEL: name: caller_point_result
; MIR: ADJCALLSTACKDOWN 6, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_point_result_callee
; MIR: ADJCALLSTACKUP 6, 2
entry:
  %result = alloca %Point, align 2
  call m68k_rtdcc void @pascal_point_result_callee(
      ptr sret(%Point) align 2 %result, i16 %word)
  %v_ptr = getelementptr inbounds %Point, ptr %result, i32 0, i32 0
  %v = load i16, ptr %v_ptr, align 2
  ret i16 %v
}

define i16 @caller_rect_result(i16 %word) {
; MIR-LABEL: name: caller_rect_result
; MIR: ADJCALLSTACKDOWN 6, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_rect_result_callee
; MIR: ADJCALLSTACKUP 6, 2
entry:
  %result = alloca %Rect, align 2
  call m68k_rtdcc void @pascal_rect_result_callee(
      ptr sret(%Rect) align 2 %result, i16 %word)
  %top_ptr = getelementptr inbounds %Rect, ptr %result, i32 0, i32 0
  %top = load i16, ptr %top_ptr, align 2
  ret i16 %top
}

define i16 @caller_noarg_rect_result() {
; MIR-LABEL: name: caller_noarg_rect_result
; MIR: ADJCALLSTACKDOWN 4, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_noarg_rect_result_callee
; MIR: ADJCALLSTACKUP 4, 0
entry:
  %result = alloca %Rect, align 2
  call m68k_rtdcc void @pascal_noarg_rect_result_callee(
      ptr sret(%Rect) align 2 %result)
  %top_ptr = getelementptr inbounds %Rect, ptr %result, i32 0, i32 0
  %top = load i16, ptr %top_ptr, align 2
  ret i16 %top
}

define m68k_rtdcc void @pascal_pair_result_definition(
    ptr noalias sret(%BytePair) align 1 %result, i16 %word) {
; ASM-LABEL: pascal_pair_result_definition:
; ASM-DAG: move.b {{.*}}(6,%sp)
; ASM-DAG: move.b {{.*}}(7,%sp)
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  %value = trunc i16 %word to i8
  %first_ptr = getelementptr inbounds %BytePair, ptr %result, i32 0, i32 0
  %second_ptr = getelementptr inbounds %BytePair, ptr %result, i32 0, i32 1
  store volatile i8 %value, ptr %first_ptr, align 1
  store volatile i8 %value, ptr %second_ptr, align 1
  ret void
}

define m68k_rtdcc void @pascal_point_result_definition(
    ptr noalias sret(%Point) align 2 %result, i16 %word) {
; ASM-LABEL: pascal_point_result_definition:
; ASM-DAG: move.w {{.*}}(6,%sp)
; ASM-DAG: move.w {{.*}}(8,%sp)
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  %v_ptr = getelementptr inbounds %Point, ptr %result, i32 0, i32 0
  %h_ptr = getelementptr inbounds %Point, ptr %result, i32 0, i32 1
  store volatile i16 %word, ptr %v_ptr, align 2
  store volatile i16 %word, ptr %h_ptr, align 2
  ret void
}

define m68k_rtdcc void @pascal_rect_result_definition(
    ptr noalias sret(%Rect) align 2 %result, i16 %word) {
; ASM-LABEL: pascal_rect_result_definition:
; ASM: move.l (6,%sp)
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  %top_ptr = getelementptr inbounds %Rect, ptr %result, i32 0, i32 0
  %right_ptr = getelementptr inbounds %Rect, ptr %result, i32 0, i32 3
  store volatile i16 %word, ptr %top_ptr, align 2
  store volatile i16 %word, ptr %right_ptr, align 2
  ret void
}

define m68k_rtdcc void @pascal_noarg_rect_result_definition(
    ptr noalias sret(%Rect) align 2 %result) {
; ASM-LABEL: pascal_noarg_rect_result_definition:
; ASM: move.l (4,%sp)
; ASM-NOT: adda.l
; ASM: rts
entry:
  %top_ptr = getelementptr inbounds %Rect, ptr %result, i32 0, i32 0
  store volatile i16 17, ptr %top_ptr, align 2
  ret void
}
