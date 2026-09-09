; RUN: llc -mtriple=m68k-apple-classic -stop-after=finalize-isel -o - %s \
; RUN:   | FileCheck --check-prefix=MIR %s
; RUN: llc -mtriple=m68k-apple-classic -verify-machineinstrs -o - %s \
; RUN:   | FileCheck --check-prefix=ASM %s

@float_sink = global float 0.0, align 2
@double_sink = global double 0.0, align 2

declare m68k_rtdcc float @pascal_float_result_callee(i16)
declare m68k_rtdcc double @pascal_double_result_callee(i16)
declare m68k_rtdcc double @pascal_noarg_double_result_callee()

define void @caller_float_result(i16 %word) {
; MIR-LABEL: name: caller_float_result
; MIR: ADJCALLSTACKDOWN 6, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_float_result_callee
; MIR: ADJCALLSTACKUP 6, 2
entry:
  %result = call m68k_rtdcc float @pascal_float_result_callee(i16 %word)
  store volatile float %result, ptr @float_sink, align 2
  ret void
}

define void @caller_double_result(i16 %word) {
; MIR-LABEL: name: caller_double_result
; MIR: ADJCALLSTACKDOWN 6, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_double_result_callee
; MIR: ADJCALLSTACKUP 6, 2
entry:
  %result = call m68k_rtdcc double @pascal_double_result_callee(i16 %word)
  store volatile double %result, ptr @double_sink, align 2
  ret void
}

define void @caller_noarg_double_result() {
; MIR-LABEL: name: caller_noarg_double_result
; MIR: ADJCALLSTACKDOWN 4, 0
; MIR: CALLb target-flags(m68k-absolute) @pascal_noarg_double_result_callee
; MIR: ADJCALLSTACKUP 4, 0
entry:
  %result = call m68k_rtdcc double @pascal_noarg_double_result_callee()
  store volatile double %result, ptr @double_sink, align 2
  ret void
}

define void @caller_float_result_indirect(ptr %procedure, i16 %word) {
entry:
  %result = call m68k_rtdcc float %procedure(i16 %word)
  store volatile float %result, ptr @float_sink, align 2
  ret void
}

define void @caller_double_result_indirect(ptr %procedure, i16 %word) {
entry:
  %result = call m68k_rtdcc double %procedure(i16 %word)
  store volatile double %result, ptr @double_sink, align 2
  ret void
}

define m68k_rtdcc float @pascal_float_result_definition(i16 %word) {
; ASM-LABEL: pascal_float_result_definition:
; ASM: move.l {{.*}}(6,%sp)
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  ret float 1.0
}

define m68k_rtdcc double @pascal_double_result_definition(i16 %word) {
; ASM-LABEL: pascal_double_result_definition:
; ASM: move.l (6,%sp), [[RESULT:%a[0-6]]]
; ASM-DAG: move.l {{.*}}, ([[RESULT]])
; ASM-DAG: {{(clr|move)\.l}}{{.*}}(4,[[RESULT]])
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  ret double 1.0
}

define m68k_rtdcc double @pascal_noarg_double_result_definition() {
; ASM-LABEL: pascal_noarg_double_result_definition:
; ASM: move.l (4,%sp), [[NOARG_RESULT:%a[0-6]]]
; ASM-DAG: move.l {{.*}}, ([[NOARG_RESULT]])
; ASM-DAG: {{(clr|move)\.l}}{{.*}}(4,[[NOARG_RESULT]])
; ASM-NOT: adda.l
; ASM: rts
entry:
  ret double 1.0
}
