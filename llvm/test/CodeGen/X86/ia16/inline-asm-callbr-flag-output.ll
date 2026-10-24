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

; The default and indirect destinations can name the same IR block. Keep the
; flag-output value valid on both paths after the indirect edge is split.
; IA16-LABEL: goto_carry_same_target:
; IA16:       # Inline asm indirect target
; IA16-386-LABEL: goto_carry_same_target:
; IA16-386:       # Inline asm indirect target
define i16 @goto_carry_same_target(i16 %x) {
entry:
  %flag = callbr i16 asm sideeffect "cmpw $$1, $1; jc ${2:l}", "={@ccc},r,!i,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
          to label %target [label %target]
target:
  %adjusted = add i16 %flag, 1
  ret i16 %adjusted
}

; The flag-output SETCC expansion must not retain edges for a later asm-goto
; that is moved into the expansion's sink block.
; IA16-LABEL: flag_before_asm_goto:
; IA16:       cmpw $1,
; IA16:       # Inline asm indirect target
; IA16-386-LABEL: flag_before_asm_goto:
; IA16-386:       cmpw $1,
; IA16-386:       # Inline asm indirect target
define i16 @flag_before_asm_goto(i16 %x) {
entry:
  %flag = call i8 asm sideeffect "cmpw $$1, $1", "={@ccc},r,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
  %flag16 = zext i8 %flag to i16
  callbr void asm sideeffect "testw $0, $0; jz ${1:l}", "r,!i,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
          to label %fallthrough [label %asm_target]
fallthrough:
  ret i16 %flag16
asm_target:
  %adjusted = add i16 %flag16, 1
  ret i16 %adjusted
}

; The asm-goto target is also a normal successor after the callbr. Its PHI
; inputs must follow the transferred normal edge while the indirect edge stays
; attached to the block containing INLINEASM_BR.
; IA16-LABEL: flag_before_asm_goto_with_phi:
; IA16:       cmpw $1,
; IA16:       # Inline asm indirect target
; IA16-386-LABEL: flag_before_asm_goto_with_phi:
; IA16-386:       cmpw $1,
; IA16-386:       # Inline asm indirect target
define i16 @flag_before_asm_goto_with_phi(i16 %x) {
entry:
  %flag = call i8 asm sideeffect "cmpw $$1, $1", "={@ccc},r,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
  %flag16 = zext i8 %flag to i16
  callbr void asm sideeffect "testw $0, $0; jz ${1:l}", "r,!i,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
          to label %after [label %target]
after:
  %is_zero = icmp eq i16 %x, 0
  br i1 %is_zero, label %target, label %fallthrough
fallthrough:
  ret i16 %flag16
target:
  %result = phi i16 [ %flag16, %entry ], [ %x, %after ]
  ret i16 %result
}
