; RUN: llc -mtriple=m68k-apple-classic -stop-after=finalize-isel -o - %s \
; RUN:   | FileCheck --check-prefix=MIR %s
; RUN: llc -mtriple=m68k-apple-classic -verify-machineinstrs -o - %s \
; RUN:   | FileCheck --check-prefix=ASM %s

@sink_float = global float 0.0, align 2
@sink_double = global double 0.0, align 2
@sink_word = global i16 0, align 2

%Point = type { i16, i16 }

declare m68k_rtdcc void @pascal_mixed(float, double, i16)
declare m68k_rtdcc i16 @pascal_word_result(float)
declare m68k_rtdcc double @pascal_double_result(double)
declare m68k_rtdcc %Point @pascal_point_result(float)

define void @caller_mixed(float %real, double %wide, i16 %tag) {
; MIR-LABEL: name: caller_mixed
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_float_bits_to_extended
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_double_bits_to_extended
; MIR: ADJCALLSTACKDOWN 10, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_mixed
; MIR: ADJCALLSTACKUP 10, 10
entry:
  call m68k_rtdcc void @pascal_mixed(float %real, double %wide, i16 %tag)
  ret void
}

define i16 @caller_word_result(float %real) {
; MIR-LABEL: name: caller_word_result
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_float_bits_to_extended
; MIR: ADJCALLSTACKDOWN 6, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_word_result
; MIR: ADJCALLSTACKUP 6, 4
entry:
  %result = call m68k_rtdcc i16 @pascal_word_result(float %real)
  ret i16 %result
}

define double @caller_double_result(double %wide) {
; MIR-LABEL: name: caller_double_result
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_double_bits_to_extended
; MIR: ADJCALLSTACKDOWN 8, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_double_result
; MIR: ADJCALLSTACKUP 8, 4
entry:
  %result = call m68k_rtdcc double @pascal_double_result(double %wide)
  ret double %result
}

define i16 @caller_point_result(float %real) {
; MIR-LABEL: name: caller_point_result
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_float_bits_to_extended
; MIR: ADJCALLSTACKDOWN 8, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_point_result
; MIR: ADJCALLSTACKUP 8, 4
entry:
  %result = call m68k_rtdcc %Point @pascal_point_result(float %real)
  %first = extractvalue %Point %result, 0
  ret i16 %first
}

define void @caller_indirect(ptr %procedure, float %real, double %wide) {
; MIR-LABEL: name: caller_indirect
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_float_bits_to_extended
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_double_bits_to_extended
; MIR: ADJCALLSTACKDOWN 8, 0
; MIR: CALL
; MIR: ADJCALLSTACKUP 8, 8
entry:
  call m68k_rtdcc void %procedure(float %real, double %wide)
  ret void
}

define m68k_rtdcc void @pascal_mixed_definition(
    float %real, double %wide, i16 %tag) {
; MIR-LABEL: name: pascal_mixed_definition
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_extended_to_float_bits
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_extended_to_double_bits
; ASM-LABEL: pascal_mixed_definition:
; ASM: __mac68k_extended_to_float_bits
; ASM: __mac68k_extended_to_double_bits
; ASM: adda.l #10, %sp
; ASM: rts
entry:
  store volatile float %real, ptr @sink_float, align 2
  store volatile double %wide, ptr @sink_double, align 2
  store volatile i16 %tag, ptr @sink_word, align 2
  ret void
}

define m68k_rtdcc i16 @pascal_word_result_definition(float %real) {
; MIR-LABEL: name: pascal_word_result_definition
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_extended_to_float_bits
; ASM-LABEL: pascal_word_result_definition:
; ASM: __mac68k_extended_to_float_bits
; ASM: adda.l #4, %sp
; ASM: rts
entry:
  store volatile float %real, ptr @sink_float, align 2
  ret i16 23
}

define m68k_rtdcc double @pascal_double_result_definition(double %wide) {
; MIR-LABEL: name: pascal_double_result_definition
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_extended_to_double_bits
; ASM-LABEL: pascal_double_result_definition:
; ASM: __mac68k_extended_to_double_bits
; ASM: adda.l #4, %sp
; ASM: rts
entry:
  ret double %wide
}


define m68k_rtdcc %Point @pascal_point_result_definition(float %real) {
; MIR-LABEL: name: pascal_point_result_definition
; MIR: CALLb target-flags(m68k-absolute) &__mac68k_extended_to_float_bits
; ASM-LABEL: pascal_point_result_definition:
; ASM: __mac68k_extended_to_float_bits
; ASM: adda.l #4, %sp
; ASM: rts
entry:
  store volatile float %real, ptr @sink_float, align 2
  %value0 = insertvalue %Point poison, i16 1, 0
  %value1 = insertvalue %Point %value0, i16 2, 1
  ret %Point %value1
}
