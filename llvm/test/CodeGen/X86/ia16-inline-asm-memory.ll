; RUN: llc -mtriple=ia16-none-elf -mcpu=pentium -verify-machineinstrs -filetype=obj %s -o %t
; RUN: llc -mtriple=ia16-none-elf -mcpu=pentium -stop-after=register-coalescer %s -o - | FileCheck %s --check-prefix=MIR
; RUN: llvm-objdump --triple=ia16-none-elf -d %t | FileCheck %s
;
; INLINEASM memory operands must use encodable 16-bit address registers even
; when scalar inputs and clobbers put pressure on the generic GR16 class.
; MIR: class: gr16_addr
; MIR: INLINEASM
; MIR: class: gr16_addr
; MIR: INLINEASM{{.*}}early-clobber $ax{{.*}}early-clobber $bx{{.*}}early-clobber $cx{{.*}}early-clobber $dx
; CHECK-LABEL: <write>:
; CHECK: movw %ax, (%{{(bx|bp|si|di)}})
; CHECK-LABEL: <compare_exchange>:
; CHECK: cmpxchg8b (%{{(bx|bp|si|di)}})

target triple = "ia16-none-elf"
define void @write(ptr %p, i16 %value) {
  call void asm sideeffect "movw $1, $0", "=*m,{ax},~{flags}"(ptr elementtype(i16) %p, i16 %value)
  ret void
}
define void @compare_exchange(ptr %p) {
  call void asm sideeffect "lock cmpxchg8b $0", "*m,~{eax},~{ebx},~{ecx},~{edx},~{flags}"(ptr elementtype(i64) %p)
  ret void
}
