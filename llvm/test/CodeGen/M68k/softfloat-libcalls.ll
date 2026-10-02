; RUN: llc -mtriple=m68k-unknown-elf -mcpu=M68000 \
; RUN:   -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-unknown-elf -mcpu=M68040 \
; RUN:   -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-unknown-elf -mcpu=M68040 -mattr=+native-fpu \
; RUN:   -verify-machineinstrs < %s | FileCheck %s

@float_result = global float 0.0, align 4
@double_result = global double 0.0, align 4

define float @add_float(float %left, float %right) nounwind {
; CHECK-LABEL: add_float:
; CHECK: {{(jsr|jmp)}}{{.*}}__addsf3
entry:
  %value = fadd float %left, %right
  store volatile float %value, ptr @float_result, align 4
  ret float %value
}

define float @subtract_float(float %left, float %right) nounwind {
; CHECK-LABEL: subtract_float:
; CHECK: {{(jsr|jmp)}}{{.*}}__subsf3
entry:
  %value = fsub float %left, %right
  store volatile float %value, ptr @float_result, align 4
  ret float %value
}

define float @multiply_float(float %left, float %right) nounwind {
; CHECK-LABEL: multiply_float:
; CHECK: {{(jsr|jmp)}}{{.*}}__mulsf3
entry:
  %value = fmul float %left, %right
  store volatile float %value, ptr @float_result, align 4
  ret float %value
}

define float @divide_float(float %left, float %right) nounwind {
; CHECK-LABEL: divide_float:
; CHECK: {{(jsr|jmp)}}{{.*}}__divsf3
entry:
  %value = fdiv float %left, %right
  store volatile float %value, ptr @float_result, align 4
  ret float %value
}

define double @add_double(double %left, double %right) nounwind {
; CHECK-LABEL: add_double:
; CHECK: {{(jsr|jmp)}}{{.*}}__adddf3
entry:
  %value = fadd double %left, %right
  store volatile double %value, ptr @double_result, align 4
  ret double %value
}

define double @subtract_double(double %left, double %right) nounwind {
; CHECK-LABEL: subtract_double:
; CHECK: {{(jsr|jmp)}}{{.*}}__subdf3
entry:
  %value = fsub double %left, %right
  store volatile double %value, ptr @double_result, align 4
  ret double %value
}

define double @multiply_double(double %left, double %right) nounwind {
; CHECK-LABEL: multiply_double:
; CHECK: {{(jsr|jmp)}}{{.*}}__muldf3
entry:
  %value = fmul double %left, %right
  store volatile double %value, ptr @double_result, align 4
  ret double %value
}

define double @divide_double(double %left, double %right) nounwind {
; CHECK-LABEL: divide_double:
; CHECK: {{(jsr|jmp)}}{{.*}}__divdf3
entry:
  %value = fdiv double %left, %right
  store volatile double %value, ptr @double_result, align 4
  ret double %value
}
