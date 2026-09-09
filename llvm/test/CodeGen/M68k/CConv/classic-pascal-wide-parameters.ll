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
; MIR: CALLb target-flags(m68k-absolute) @pascal_wide_parameter_callee
; MIR: ADJCALLSTACKUP 8, 8
entry:
  call m68k_rtdcc void @pascal_wide_parameter_callee(i64 %value)
  ret void
}

define i64 @caller_wide_parameter_result(i64 %value) {
; MIR-LABEL: name: caller_wide_parameter_result
; MIR: ADJCALLSTACKDOWN 12, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_wide_parameter_result_callee
; MIR: ADJCALLSTACKUP 12, 8
entry:
  %result = call m68k_rtdcc i64 @pascal_wide_parameter_result_callee(
      i64 %value)
  ret i64 %result
}

define i64 @caller_mixed_wide_parameter(i16 %head, i64 %wide, i32 %tail) {
; MIR-LABEL: name: caller_mixed_wide_parameter
; MIR: ADJCALLSTACKDOWN 18, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_mixed_wide_parameter_callee
; MIR: ADJCALLSTACKUP 18, 14
entry:
  %result = call m68k_rtdcc i64 @pascal_mixed_wide_parameter_callee(
      i16 %head, i64 %wide, i32 %tail)
  ret i64 %result
}

define i64 @caller_float_wide_parameter(float %real, i64 %wide) {
; MIR-LABEL: name: caller_float_wide_parameter
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_float_bits_to_extended
; MIR: ADJCALLSTACKDOWN 16, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_float_wide_parameter_callee
; MIR: ADJCALLSTACKUP 16, 12
entry:
  %result = call m68k_rtdcc i64 @pascal_float_wide_parameter_callee(
      float %real, i64 %wide)
  ret i64 %result
}


define i16 @caller_wide_parameter_point(i64 %value) {
; MIR-LABEL: name: caller_wide_parameter_point
; MIR: ADJCALLSTACKDOWN 12, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_wide_parameter_point_callee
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
; ASM-DAG: move.l (8,%sp), [[LOW:%d[0-7]]]
; ASM-DAG: move.l (12,%sp), [[RESULT:%a[0-6]]]
; ASM: move.l (4,%sp), ([[RESULT]])
; ASM: move.l [[LOW]], (4,[[RESULT]])
; ASM: adda.l #8, %sp
; ASM: rts
entry:
  ret i64 %value
}

define m68k_rtdcc i64 @pascal_mixed_wide_parameter_definition(
    i16 %head, i64 %wide, i32 %tail) {
; ASM-LABEL: pascal_mixed_wide_parameter_definition:
; The XORs use a saved data register; include that four-byte save when
; checking the Pascal parameter and result-pointer offsets.
; ASM: suba.l #4, %sp
; ASM: movem.l %d2, (0,%sp)
; ASM: move.w (20,%sp), [[HEAD:%d[0-7]]]
; ASM: ext.l [[HEAD]]
; ASM: move.l (16,%sp), [[WIDE_LOW:%d[0-7]]]
; ASM: eor.l [[HEAD]], [[WIDE_LOW]]
; ASM: move.l (8,%sp), [[TAIL:%d[0-7]]]
; ASM: eor.l [[WIDE_LOW]], [[TAIL]]
; ASM: move.l (12,%sp), [[WIDE_HIGH:%d[0-7]]]
; ASM: move.l (22,%sp), [[MIXED_RESULT:%a[0-6]]]
; ASM: move.l [[TAIL]], (4,[[MIXED_RESULT]])
; ASM: moveq #31, [[SHIFT:%d[0-7]]]
; ASM: asr.l [[SHIFT]], [[HEAD]]
; ASM: eor.l [[WIDE_HIGH]], [[HEAD]]
; ASM: move.l [[HEAD]], ([[MIXED_RESULT]])
; ASM: movem.l (0,%sp), %d2
; ASM: adda.l #4, %sp
; ASM: adda.l #14, %sp
; ASM: rts
entry:
  %head64 = sext i16 %head to i64
  %tail64 = zext i32 %tail to i64
  %with_head = xor i64 %wide, %head64
  %result = xor i64 %with_head, %tail64
  ret i64 %result
}
