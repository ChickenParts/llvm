; RUN: llc -mtriple=ia16-pc-windows-elf -stop-after=finalize-isel -o - %s | FileCheck %s --check-prefix=WIN
; RUN: llc -mtriple=ia16-none-elf -stop-after=finalize-isel -o - %s | FileCheck %s --check-prefix=GNU
; RUN: llc -mtriple=ia16-pc-windows-elf -o - %s | FileCheck %s --check-prefix=ASM

declare void @foreign()
define void @caller() {
  call void @foreign()
  ret void
}
define void @clobber() {
  call void asm sideeffect "movw $$1, %bx", "~{bx}"()
  ret void
}
; WIN: CALLpcrel16 @foreign, CustomRegMask($bp,$bph,$bpl,$di,$dih,$dil,$si,$sih,$sil)
; GNU: CALLpcrel16 @foreign, CustomRegMask($bh,$bl,$bp,$bph,$bpl,$bx,$di,$dih,$dil,$si,$sih,$sil)
; ASM-LABEL: clobber:
; ASM-NOT: pushw %bx
; ASM: movw $1, %bx
; ASM-NOT: popw %bx
; ASM: ret

declare cc 128 void @far_foreign()
declare x86_watcallcc void @wat_foreign()
declare x86_stdcall16cc void @stdcall_foreign()
define void @other_calls() {
  call cc 128 void @far_foreign()
  call x86_watcallcc void @wat_foreign()
  call x86_stdcall16cc void @stdcall_foreign()
  ret void
}
; WIN: FARCALL16i @far_foreign, 0, CustomRegMask($bp,$bph,$bpl,$di,$dih,$dil,$si,$sih,$sil)
; WIN: CALL{{.*}} @wat_foreign, CustomRegMask($ah,$al,$ax,$bh,$bl,$bp,$bph,$bpl,$bx,$ch,$cl,$cx,$dh,$di,$dih,$dil,$dl,$dx,$si,$sih,$sil)
; WIN: CALL{{.*}} @stdcall_foreign, CustomRegMask($bh,$bl,$bp,$bph,$bpl,$bx,$di,$dih,$dil,$si,$sih,$sil)
; GNU: FARCALL16i @far_foreign, 0, CustomRegMask($bh,$bl,$bp,$bph,$bpl,$bx,$di,$dih,$dil,$si,$sih,$sil)
