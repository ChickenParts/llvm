; RUN: llc -mtriple=m68k-unknown-elf -mcpu=M68000 \
; RUN:   -verify-machineinstrs < %s | FileCheck %s

@result = global i64 0, align 4

define i64 @multiply_i64(i64 %left, i64 %right) nounwind {
; CHECK-LABEL: multiply_i64:
; CHECK: {{(jsr|jmp)}}{{.*}}__muldi3
entry:
  %value = mul i64 %left, %right
  store volatile i64 %value, ptr @result, align 4
  ret i64 %value
}

define i64 @divide_i64(i64 %left, i64 %right) nounwind {
; CHECK-LABEL: divide_i64:
; CHECK: {{(jsr|jmp)}}{{.*}}__divdi3
entry:
  %value = sdiv i64 %left, %right
  store volatile i64 %value, ptr @result, align 4
  ret i64 %value
}

define i64 @divide_u64(i64 %left, i64 %right) nounwind {
; CHECK-LABEL: divide_u64:
; CHECK: {{(jsr|jmp)}}{{.*}}__udivdi3
entry:
  %value = udiv i64 %left, %right
  store volatile i64 %value, ptr @result, align 4
  ret i64 %value
}

define i64 @remainder_i64(i64 %left, i64 %right) nounwind {
; CHECK-LABEL: remainder_i64:
; CHECK: {{(jsr|jmp)}}{{.*}}__moddi3
entry:
  %value = srem i64 %left, %right
  store volatile i64 %value, ptr @result, align 4
  ret i64 %value
}

define i64 @remainder_u64(i64 %left, i64 %right) nounwind {
; CHECK-LABEL: remainder_u64:
; CHECK: {{(jsr|jmp)}}{{.*}}__umoddi3
entry:
  %value = urem i64 %left, %right
  store volatile i64 %value, ptr @result, align 4
  ret i64 %value
}
