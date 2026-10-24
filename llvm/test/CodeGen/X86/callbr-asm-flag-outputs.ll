; RUN: llc -mtriple=i386-none-elf -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=x86_64-none-elf -verify-machineinstrs < %s | FileCheck %s

; Flag outputs remain available on each callbr indirect edge.
; CHECK-LABEL: goto_carry:
; CHECK:       #NO_APP
; CHECK:       Inline asm indirect target
; CHECK-NOT:   jb
; CHECK:       setb
; CHECK-NOT:   jb
; CHECK:       ret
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

; Multiple flag outputs used in the same indirect target share EFLAGS.
; CHECK-LABEL: goto_multiple_flags_same_target:
; CHECK:       #NO_APP
; CHECK:       Inline asm indirect target
; CHECK-NOT:   jb
; CHECK-NOT:   jae
; CHECK-DAG:   setb
; CHECK-DAG:   setae
; CHECK-NOT:   jb
; CHECK-NOT:   jae
; CHECK:       ret
define i16 @goto_multiple_flags_same_target(i16 %x) {
entry:
  %flags = callbr { i16, i16 } asm sideeffect "cmpw $$1, $2; jc ${3:l}", "={@ccc},={@ccae},r,!i,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
          to label %fallthrough [label %asm_target]
fallthrough:
  ret i16 0
asm_target:
  %carry_flag = extractvalue { i16, i16 } %flags, 0
  %no_carry_flag = extractvalue { i16, i16 } %flags, 1
  %flags_sum = add i16 %carry_flag, %no_carry_flag
  ret i16 %flags_sum
}
