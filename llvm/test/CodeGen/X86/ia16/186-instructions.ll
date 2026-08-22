; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 \
; RUN:   -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK-8086
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 \
; RUN:   -verify-machineinstrs < %s | FileCheck %s --check-prefix=CHECK-8086
; RUN: llc -mtriple=ia16-none-elf -mcpu=80186 -O0 \
; RUN:   -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=80186 -O2 \
; RUN:   -verify-machineinstrs < %s -o /dev/null
;
; Verify the architectural requirement: baseline CodeGen must expand every
; 80186-only opportunity to an encodable 8086 sequence. Whether the optimizer
; chooses a shorter 80186 spelling is deliberately not part of this test; the
; MC CPU-floor tests cover positive acceptance of those encodings.

declare void @take_i16(i16)

; A constant stack argument is a real opportunity for PUSH imm16.
define void @test_push_imm() #0 {
; CHECK-8086-LABEL: test_push_imm:
; CHECK-8086-NOT: pushw $1234
; CHECK-8086: movw $1234
; CHECK-8086: pushw
  call void @take_i16(i16 1234)
  ret void
}

; Three-operand IMUL is an 80186 instruction. The baseline expands constant
; multiplication into 8086 arithmetic.
define i16 @test_imul_imm(i16 %a) #0 {
; CHECK-8086-LABEL: test_imul_imm:
; CHECK-8086-NOT: imulw $17
  %r = mul i16 %a, 17
  ret i16 %r
}

; Arbitrary immediate shift counts use C0/C1 on 80186+. The 8086 must use
; count-one shifts or CL and must not emit the newer immediate encoding.
define i16 @test_shift_imm(i16 %a) #0 {
; CHECK-8086-LABEL: test_shift_imm:
; CHECK-8086-NOT: shlw $4
; CHECK-8086: shlw
  %r = shl i16 %a, 4
  ret i16 %r
}

attributes #0 = { nounwind }
