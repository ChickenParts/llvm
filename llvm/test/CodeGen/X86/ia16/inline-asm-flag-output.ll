; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs < %s | FileCheck %s --check-prefix=IA16
; RUN: llc -mtriple=i386-none-elf -verify-machineinstrs < %s | FileCheck %s --check-prefix=X86

; IA16-LABEL: carry:
; IA16:       cmpw $1,
; IA16:       movb $1, %al
; IA16:       jb
; IA16:       movb $0, %al
; IA16:       retw
;
; X86-LABEL: carry:
; X86:       cmpw $1,
; X86:       setb %al
; X86:       retl
define i8 @carry(i16 %x) {
entry:
  %flag = call i8 asm sideeffect "cmpw $$1, $1", "={@ccc},r,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
  ret i8 %flag
}
