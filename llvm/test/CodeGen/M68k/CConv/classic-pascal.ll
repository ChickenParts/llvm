; RUN: llc -mtriple=m68k-apple-classic -stop-after=finalize-isel -o - %s \
; RUN:   | FileCheck --check-prefix=MIR %s
; RUN: llc -mtriple=m68k-apple-classic -o - %s \
; RUN:   | FileCheck --check-prefix=ASM %s

%Point = type { i16, i16 }
%Rect = type { i16, i16, i16, i16 }

@sink8 = global i8 0, align 1
@sink16 = global i16 0, align 2
@sink32 = global i32 0, align 2
@sinkptr = global ptr null, align 2

declare m68k_rtdcc void @pascal_callee(i16, i32, ptr)
declare m68k_rtdcc void @pascal_byte_callee(i8)
declare m68k_rtdcc void @pascal_aggregate_callee(
    ptr byval(%Point) align 2, ptr byval(%Rect) align 2, i16)

define void @caller(i16 %word, i32 %long, ptr %pointer) {
; MIR-LABEL: name: caller
; MIR: ADJCALLSTACKDOWN 10, 0
; MIR: CALLb @pascal_callee
; MIR: ADJCALLSTACKUP 10, 10
entry:
  call m68k_rtdcc void @pascal_callee(i16 %word, i32 %long, ptr %pointer)
  ret void
}

define void @caller_byte(i8 %byte) {
; MIR-LABEL: name: caller_byte
; MIR: ADJCALLSTACKDOWN 2, 0
; MIR: CALLb @pascal_byte_callee
; MIR: ADJCALLSTACKUP 2, 2
entry:
  call m68k_rtdcc void @pascal_byte_callee(i8 %byte)
  ret void
}

define void @caller_aggregate(ptr %point, ptr %rect, i16 %tag) {
; MIR-LABEL: name: caller_aggregate
; MIR: ADJCALLSTACKDOWN 14, 0
; MIR: CALLb @pascal_aggregate_callee
; MIR: ADJCALLSTACKUP 14, 14
entry:
  call m68k_rtdcc void @pascal_aggregate_callee(
      ptr byval(%Point) align 2 %point,
      ptr byval(%Rect) align 2 %rect,
      i16 %tag)
  ret void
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
; ASM-DAG: move.w (14,%sp)
; ASM-DAG: move.w (16,%sp)
; ASM-DAG: move.w (6,%sp)
; ASM-DAG: move.w (12,%sp)
; ASM-DAG: move.w (4,%sp)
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
