; RUN: llc -mtriple=i386-none-elf -verify-machineinstrs -o /dev/null < %s
; RUN: llc -mtriple=x86_64-none-elf -verify-machineinstrs -o /dev/null < %s

; Flag outputs remain available on each callbr indirect edge.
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

; Multiple flag outputs can be reconstructed in distinct indirect targets.
define i16 @goto_multiple_flags(i16 %x) {
entry:
  %flags = callbr { i16, i16 } asm sideeffect "cmpw $$1, $2; jc ${3:l}; jmp ${4:l}", "={@ccc},={@ccae},r,!i,!i,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
          to label %fallthrough [label %carry, label %no_carry]
fallthrough:
  ret i16 0
carry:
  %carry_flag = extractvalue { i16, i16 } %flags, 0
  %carry_adjusted = add i16 %carry_flag, 1
  ret i16 %carry_adjusted
no_carry:
  %no_carry_flag = extractvalue { i16, i16 } %flags, 1
  %no_carry_adjusted = add i16 %no_carry_flag, 1
  ret i16 %no_carry_adjusted
}
