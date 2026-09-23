; RUN: llc -mtriple=vax-unknown-elf -asm-verbose=false -verify-machineinstrs < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -mtriple=vax-unknown-elf -asm-verbose=false -verify-machineinstrs -filetype=obj < %s -o %t.o

declare void @sink()

; The 24 calls make this conditional branch exceed the signed PC8 range while
; remaining within signed PC16. LLVM MC must assemble the compiler's long form.
define void @conditional_pc8_forward(i1 %take_exit) {
entry:
  br i1 %take_exit, label %exit, label %filler
filler:
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  call void @sink()
  br label %exit
exit:
  ret void
}
; ASM-LABEL: conditional_pc8_forward:
; ASM:       beql [[SHORT_SKIP:\.Ltmp[0-9]+]]
; ASM-NEXT:  jmp
; ASM-NEXT:  [[SHORT_SKIP]]:

; Inline assembly makes the block displacement exceed signed PC16 without
; making the code generator estimate the size of that assembly.
define i32 @conditional_pc32_forward(i32 %a) {
entry:
  %take_exit = icmp eq i32 %a, 21
  br i1 %take_exit, label %join, label %padding
padding:
  call void asm sideeffect ".rept 40000\0Anop\0A.endr", ""()
  br label %join
join:
  ret i32 %a
}
; ASM-LABEL: conditional_pc32_forward:
; ASM:       bneq [[FORWARD_SKIP:\.Ltmp[0-9]+]]
; ASM-NEXT:  jmp
; ASM-NEXT:  [[FORWARD_SKIP]]:

define i32 @conditional_pc32_backward(i32 %n) {
entry:
  br label %loop
loop:
  %count = phi i32 [ %n, %entry ], [ %next, %loop ]
  call void asm sideeffect ".rept 40000\0Anop\0A.endr", ""()
  %next = sub i32 %count, 1
  %more = icmp ne i32 %next, 0
  br i1 %more, label %loop, label %exit
exit:
  ret i32 %next
}
; ASM-LABEL: conditional_pc32_backward:
; ASM:       beql [[BACKWARD_SKIP:\.Ltmp[0-9]+]]
; ASM-NEXT:  jmp
; ASM-NEXT:  [[BACKWARD_SKIP]]:

define void @unconditional_pc32_backward() {
entry:
  br label %loop
loop:
  call void asm sideeffect ".rept 40000\0Anop\0A.endr", ""()
  br label %loop
}
; ASM-LABEL: unconditional_pc32_backward:
; ASM:       [[BACKWARD_LOOP:\.LBB[0-9]+_[0-9]+]]:
; ASM:       #APP
; ASM:       nop
; ASM:       jmp [[BACKWARD_LOOP]]
