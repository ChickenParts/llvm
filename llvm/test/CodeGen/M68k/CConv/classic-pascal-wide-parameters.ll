; RUN: llc -mtriple=m68k-apple-classic -stop-after=finalize-isel -o - %s \
; RUN:   | FileCheck --check-prefix=MIR %s
; RUN: llc -mtriple=m68k-apple-classic -verify-machineinstrs -o - %s \
; RUN:   | FileCheck --check-prefix=ASM %s


%Point = type { i16, i16 }

declare m68k_rtdcc void @pascal_wide_parameter_callee(i64)
declare m68k_rtdcc i64 @pascal_wide_parameter_result_callee(i64)
declare m68k_rtdcc i64 @pascal_mixed_wide_parameter_callee(i16, i64, i32)
declare m68k_rtdcc i64 @pascal_float_wide_parameter_callee(float, i64)
declare m68k_rtdcc %Point @pascal_wide_parameter_point_callee(i64)

define void @caller_wide_parameter(i64 %value) {
; MIR-LABEL: name: caller_wide_parameter
; MIR: ADJCALLSTACKDOWN 8, 0
; MIR: CALLb @pascal_wide_parameter_callee
; MIR: ADJCALLSTACKUP 8, 8
entry:
  call m68k_rtdcc void @pascal_wide_parameter_callee(i64 %value)
  ret void
}

define i64 @caller_wide_parameter_result(i64 %value) {
; MIR-LABEL: name: caller_wide_parameter_result
; MIR: ADJCALLSTACKDOWN 12, 0
; MIR: CALLb @pascal_wide_parameter_result_callee
; MIR: ADJCALLSTACKUP 12, 8
entry:
  %result = call m68k_rtdcc i64 @pascal_wide_parameter_result_callee(
      i64 %value)
  ret i64 %result
}

define i64 @caller_mixed_wide_parameter(i16 %head, i64 %wide, i32 %tail) {
; MIR-LABEL: name: caller_mixed_wide_parameter
; MIR: ADJCALLSTACKDOWN 18, 0
; MIR: CALLb @pascal_mixed_wide_parameter_callee
; MIR: ADJCALLSTACKUP 18, 14
entry:
  %result = call m68k_rtdcc i64 @pascal_mixed_wide_parameter_callee(
      i16 %head, i64 %wide, i32 %tail)
  ret i64 %result
}

define i64 @caller_float_wide_parameter(float %real, i64 %wide) {
; MIR-LABEL: name: caller_float_wide_parameter
; MIR: CALLb @__mac68k_float_bits_to_extended
; MIR: ADJCALLSTACKDOWN 16, 0
; MIR: CALLb @pascal_float_wide_parameter_callee
; MIR: ADJCALLSTACKUP 16, 12
entry:
  %result = call m68k_rtdcc i64 @pascal_float_wide_parameter_callee(
      float %real, i64 %wide)
  ret i64 %result
}


define i16 @caller_wide_parameter_point(i64 %value) {
; MIR-LABEL: name: caller_wide_parameter_point
; MIR: ADJCALLSTACKDOWN 12, 0
; MIR: CALLb @pascal_wide_parameter_point_callee
; MIR: ADJCALLSTACKUP 12, 8
entry:
  %result = call m68k_rtdcc %Point @pascal_wide_parameter_point_callee(
      i64 %value)
  %first = extractvalue %Point %result, 0
  ret i16 %first
}

define void @caller_wide_parameter_indirect(ptr %procedure, i64 %value) {
entry:
  call m68k_rtdcc void %procedure(i64 %value)
  ret void
}

define m68k_rtdcc i64 @pascal_wide_parameter_definition(i64 %value) {
; ASM-LABEL: pascal_wide_parameter_definition:
; ASM: move.l (12,%sp), [[RESULT:%a[0-6]]]
; ASM-DAG: move.l (4,%sp), ([[RESULT]])
; ASM-DAG: move.l (8,%sp), (4,[[RESULT]])
; ASM: adda.l #8, %sp
; ASM: rts
entry:
  ret i64 %value
}

define m68k_rtdcc i64 @pascal_mixed_wide_parameter_definition(
    i16 %head, i64 %wide, i32 %tail) {
; ASM-LABEL: pascal_mixed_wide_parameter_definition:
; ASM: move.l (18,%sp), [[MIXED_RESULT:%a[0-6]]]
; ASM-DAG: move.l (8,%sp), ([[MIXED_RESULT]])
; ASM-DAG: move.l (12,%sp), (4,[[MIXED_RESULT]])
; ASM: adda.l #14, %sp
; ASM: rts
entry:
  %head64 = sext i16 %head to i64
  %tail64 = zext i32 %tail to i64
  %with_head = xor i64 %wide, %head64
  %result = xor i64 %with_head, %tail64
  ret i64 %result
}
