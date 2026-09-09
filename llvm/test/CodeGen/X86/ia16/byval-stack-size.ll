; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -O2 -stop-before=x86-cf-opt %s -o - | FileCheck %s --check-prefix=MIR
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -O2 -verify-machineinstrs -filetype=obj %s -o /dev/null
;
; Each byval argument needs its complete object size, not a pointer-sized
; slot. Copies to the outgoing stack also need SS even when based on BX.
%aggregate = type { i64, i64 }
declare void @callee(ptr addrspace(2) sret(%aggregate), ptr addrspace(2) byval(%aggregate), ptr addrspace(2) byval(%aggregate))

define void @caller(ptr addrspace(2) %result, ptr addrspace(2) %left, ptr addrspace(2) %right) {
  call void @callee(ptr addrspace(2) sret(%aggregate) %result, ptr addrspace(2) byval(%aggregate) align 2 %left, ptr addrspace(2) byval(%aggregate) align 2 %right)
  ret void
}

; MIR-LABEL: name: caller
; MIR: ADJCALLSTACKDOWN32 34,
; MIR: MOV16mr {{.*}}, $ss,
; MIR: CALLpcrel16 @callee
; MIR: ADJCALLSTACKUP32 34,
