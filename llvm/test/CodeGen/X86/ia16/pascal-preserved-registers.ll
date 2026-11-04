; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O1 < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O1 -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR

declare x86_pascal16cc void @foreign()
define void @caller(ptr %p) {
; MIR-LABEL: name: caller
; MIR: CALLpcrel16 @foreign, CustomRegMask($bp,$bph,$bpl,$di,$dih,$dil,$si,$sih,$sil)
  call x86_pascal16cc void @foreign()
  store i16 42, ptr %p
  ret void
}

define x86_pascal16cc void @callee() {
; ASM-LABEL: callee:
; ASM-NOT: pushw %bx
; ASM: #APP
; ASM: movw $1, %bx
; ASM: #NO_APP
; ASM-NOT: popw %bx
; ASM: retw
  call void asm sideeffect "movw $$1, %bx", "~{bx}"()
  ret void
}

declare void @cdecl_foreign()
declare x86_stdcall16cc void @stdcall_foreign()
declare x86_watcallcc void @wat_foreign()
define void @other_calls() {
; MIR-LABEL: name: other_calls
; MIR: CALLpcrel16 @cdecl_foreign, CustomRegMask($bh,$bl,$bp,$bph,$bpl,$bx,$di,$dih,$dil,$si,$sih,$sil)
; MIR: CALLpcrel16 @stdcall_foreign, CustomRegMask($bh,$bl,$bp,$bph,$bpl,$bx,$di,$dih,$dil,$si,$sih,$sil)
; MIR: CALLpcrel16 @wat_foreign, CustomRegMask($ah,$al,$ax,$bh,$bl,$bp,$bph,$bpl,$bx,$ch,$cl,$cx,$dh,$di,$dih,$dil,$dl,$dx,$si,$sih,$sil)
  call void @cdecl_foreign()
  call x86_stdcall16cc void @stdcall_foreign()
  call x86_watcallcc void @wat_foreign()
  ret void
}

define x86_pascal16cc void @preserve_index() {
; ASM-LABEL: preserve_index:
; ASM-DAG: pushw %si
; ASM-DAG: pushw %di
; ASM: #APP
; ASM-DAG: popw %si
; ASM-DAG: popw %di
; ASM: retw
  call void asm sideeffect "", "~{si},~{di}"()
  ret void
}

define void @cdecl_preserve_bx() {
; ASM-LABEL: cdecl_preserve_bx:
; ASM: pushw %bx
; ASM: #APP
; ASM: popw %bx
; ASM: retw
  call void asm sideeffect "movw $$1, %bx", "~{bx}"()
  ret void
}
