; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs < %s | FileCheck %s --check-prefix=IA16
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -verify-machineinstrs < %s | FileCheck %s --check-prefix=IA16-386

; A flag output in a callbr must preserve both the indirect edge and the flags
; on that edge while the fallthrough result is expanded into a branch sequence.
; IA16-LABEL: goto_carry:
; IA16:       # Inline asm indirect target
; IA16:       movb $1, %al
; IA16:       jb
; IA16:       movb $0, %al
; IA16-386-LABEL: goto_carry:
; IA16-386:       # Inline asm indirect target
; IA16-386:       movb $1, %al
; IA16-386:       jb
; IA16-386:       movb $0, %al
define i16 @goto_carry(i16 %x) {
entry:
  %flag = callbr i16 asm sideeffect "cmpw $$1, $1; jc ${2:l}", "={@ccc},r,!i,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
          to label %fallthrough [label %asm_target]
fallthrough:
  ret i16 %flag
asm_target:
  %adjusted = add i16 %flag, 1
  ret i16 %adjusted
}
