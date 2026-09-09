; RUN: llc < %s -mtriple=m68k-pc-linux -verify-machineinstrs | FileCheck %s
;
; The whole-SDK trap bridge generator reads ordinary LLVM M68k C arguments
; directly from its A6 frame. Keep the backend's CCPassByVal<4, 4> layout
; explicit: aggregates retain their bytes and consume four-byte-rounded slots.

%Point = type { i16, i16 }
%Rect = type { i16, i16, i16, i16 }

define i32 @byval_offsets(ptr byval(%Point) align 2 %point,
                          ptr byval(%Rect) align 2 %rect,
                          i32 %tail) nounwind {
; CHECK-LABEL: byval_offsets:
; CHECK:       move.w (4,%sp)
; CHECK:       move.w (6,%sp)
; CHECK:       move.w (8,%sp)
; CHECK:       move.w (14,%sp)
; CHECK:       move.l (16,%sp)
entry:
  %point_v_ptr = getelementptr inbounds %Point, ptr %point, i32 0, i32 0
  %point_h_ptr = getelementptr inbounds %Point, ptr %point, i32 0, i32 1
  %rect_top_ptr = getelementptr inbounds %Rect, ptr %rect, i32 0, i32 0
  %rect_right_ptr = getelementptr inbounds %Rect, ptr %rect, i32 0, i32 3
  %point_v = load volatile i16, ptr %point_v_ptr, align 2
  %point_h = load volatile i16, ptr %point_h_ptr, align 2
  %rect_top = load volatile i16, ptr %rect_top_ptr, align 2
  %rect_right = load volatile i16, ptr %rect_right_ptr, align 2
  %point_v_32 = sext i16 %point_v to i32
  %point_h_32 = sext i16 %point_h to i32
  %rect_top_32 = sext i16 %rect_top to i32
  %rect_right_32 = sext i16 %rect_right to i32
  %sum0 = add i32 %point_v_32, %point_h_32
  %sum1 = add i32 %sum0, %rect_top_32
  %sum2 = add i32 %sum1, %rect_right_32
  %sum3 = add i32 %sum2, %tail
  ret i32 %sum3
}
