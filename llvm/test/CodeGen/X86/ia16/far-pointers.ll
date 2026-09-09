; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s | FileCheck %s

; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -filetype=obj < %s -o %t.o
; RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC

; Test addrspacecast near -> far (data, AS3)
; Should read DS and build a 32-bit seg:off pair.
define ptr addrspace(3) @near_to_far(ptr %ptr) #0 {
; CHECK-LABEL: near_to_far:
; CHECK: movw %ds, %{{[a-z]+}}
  %far = addrspacecast ptr %ptr to ptr addrspace(3)
  ret ptr addrspace(3) %far
}

; Test addrspacecast far -> near (data, AS3)
; Should extract offset (low 16 bits) and return in AX.
define ptr @far_to_near(ptr addrspace(3) %far) #0 {
; CHECK-LABEL: far_to_near:
; CHECK: retw
  %near = addrspacecast ptr addrspace(3) %far to ptr
  ret ptr %near
}

; Test far function call (X86_Far16 calling convention = cc 128)
declare cc 128 void @far_external()
define void @call_far() #0 {
; CHECK-LABEL: call_far:
; CHECK: lcallw $"far_external!"@SEG16, $far_external
  call cc 128 void @far_external()
  ret void
}

; Test far function return
define cc 128 void @far_func_ret() #0 {
; CHECK-LABEL: far_func_ret:
; CHECK: lretw
  ret void
}

; Test far pointer load via builtin
declare i16 @llvm.x86.far.load.i16(i16, i16)
define i16 @test_far_load(i16 %seg, i16 %off) #0 {
; CHECK-LABEL: test_far_load:
; CHECK: movw %{{[a-z]+}}, %es
; CHECK: %es:
  %val = call i16 @llvm.x86.far.load.i16(i16 %seg, i16 %off)
  ret i16 %val
}

; Test far pointer store via builtin
declare void @llvm.x86.far.store.i16(i16, i16, i16)
define void @test_far_store(i16 %seg, i16 %off, i16 %val) #0 {
; CHECK-LABEL: test_far_store:
; CHECK: movw %{{[a-z]+}}, %es
; CHECK: %es:
  call void @llvm.x86.far.store.i16(i16 %seg, i16 %off, i16 %val)
  ret void
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }

; RELOC: R_386_16 far_external
; RELOC-NEXT: {{.*}} R_386_SUB16 far_external!
; RELOC-NEXT: {{.*}} R_386_SEG16 far_external!
