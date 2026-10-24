; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs < %s | FileCheck %s --check-prefix=IA16
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -verify-machineinstrs < %s | FileCheck %s --check-prefix=IA16-386
; RUN: llc -mtriple=i386-none-elf -verify-machineinstrs < %s | FileCheck %s --check-prefix=X86

; IA16-LABEL: carry:
; IA16:       cmpw $1,
; IA16:       movb $1, %al
; IA16:       jb
; IA16:       movb $0, %al
; IA16:       retw
; IA16-386-LABEL: carry:
; IA16-386:       cmpw $1,
; IA16-386:       setb
; IA16-386:       retw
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

; Both flag outputs must be extracted independently from the same INLINEASM.
; Exercise narrow and wide result types so output conversion remains correct.
; IA16-LABEL: flags_i16:
; IA16:       cmpw $1,
; IA16:       {{(ja|jae|jb|jbe)}}
; IA16:       {{(ja|jae|jb|jbe)}}
; IA16-386-LABEL: flags_i16:
; IA16-386:       seta
; IA16-386:       setae
;
; X86-LABEL: flags_i16:
; X86:       cmpw $1,
; X86:       {{(seta|setb|setae|setbe)}}
; X86:       retl
declare void @use_i16(i16, i16)
define void @flags_i16(i16 %x) {
entry:
  %flags = call { i16, i16 } asm sideeffect "cmpw $$1, $2", "={@cca},={@ccae},r,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
  %carry = extractvalue { i16, i16 } %flags, 0
  %no_carry = extractvalue { i16, i16 } %flags, 1
  call void @use_i16(i16 %carry, i16 %no_carry)
  ret void
}

; IA16-LABEL: flags_i32:
; IA16:       cmpw $1,
; IA16:       {{(ja|jae|jb|jbe)}}
; IA16:       {{(ja|jae|jb|jbe)}}
; IA16-386-LABEL: flags_i32:
; IA16-386:       seta
; IA16-386:       setae
;
; X86-LABEL: flags_i32:
; X86:       cmpw $1,
; X86:       {{(seta|setb|setae|setbe)}}
; X86:       retl
declare void @use_i32(i32, i32)
define void @flags_i32(i16 %x) {
entry:
  %flags = call { i32, i32 } asm sideeffect "cmpw $$1, $2", "={@cca},={@ccae},r,~{cc},~{dirflag},~{fpsr},~{flags}"(i16 %x)
  %carry = extractvalue { i32, i32 } %flags, 0
  %no_carry = extractvalue { i32, i32 } %flags, 1
  call void @use_i32(i32 %carry, i32 %no_carry)
  ret void
}

; A flag output in a callbr must preserve both the indirect edge and the flags
; on that edge while the fallthrough result is expanded into a branch sequence.
; IA16-LABEL: goto_carry:
; IA16-386-LABEL: goto_carry:
; X86-LABEL: goto_carry:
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
