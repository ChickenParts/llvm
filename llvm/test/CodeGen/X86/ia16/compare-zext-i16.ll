; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=IA16
; RUN: llc -mtriple=i386-unknown-linux-gnu -mcpu=i386 -O2 < %s | FileCheck %s --check-prefix=I386

; These are the optimized IR forms produced by r2_bool_to_int.c at -Oz.
define i16 @ne0(i16 %x) #0 {
entry:
  %cmp = icmp ne i16 %x, 0
  %conv = zext i1 %cmp to i16
  ret i16 %conv
}

define i16 @ult(i16 %a, i16 %b) #0 {
entry:
  %cmp = icmp ult i16 %a, %b
  %conv = zext i1 %cmp to i16
  ret i16 %conv
}

; Keep %a live after the comparison and carry materialization. Its later return
; ensures the temporary used by SBB cannot destroy the original value.
define i16 @ult_lhs_live(i16 %a, i16 %b, ptr %out) #0 {
entry:
  %cmp = icmp ult i16 %a, %b
  %conv = zext i1 %cmp to i16
  store volatile i16 %conv, ptr %out, align 2
  ret i16 %a
}

; Signed comparisons need SF/OF as well as CF and must retain the general path.
define i16 @slt(i16 %a, i16 %b) #0 {
entry:
  %cmp = icmp slt i16 %a, %b
  %conv = zext i1 %cmp to i16
  ret i16 %conv
}

; The same compare flags also select a control-flow edge, so materializing the
; stored boolean must not destroy those live flags.
define i16 @ult_live_flags(i16 %a, i16 %b, ptr %out) #0 {
entry:
  %cmp = icmp ult i16 %a, %b
  %conv = zext i1 %cmp to i16
  store volatile i16 %conv, ptr %out, align 2
  br i1 %cmp, label %less, label %notless

less:
  ret i16 1

notless:
  ret i16 0
}

attributes #0 = { minsize optsize }

; IA16 can return the full boolean word directly from a carry materialization.
; 8086 does not have SETcc or MOVZX.
; IA16-LABEL: ne0:
; IA16:       cmpw $1,
; IA16:       sbbw %ax, %ax
; IA16-NEXT:  incw %ax
; IA16-NOT:   movb $0, %ah
; IA16-NOT:   jne

; Unsigned less-than is directly represented by CF from CMP.
; IA16-LABEL: ult:
; IA16:       cmpw
; IA16:       sbbw %ax, %ax
; IA16-NEXT:  negw %ax
; IA16-NOT:   movb $0, %ah
; IA16-NOT:   jb

; A live compare input remains available after carry materialization.
; IA16-LABEL: ult_lhs_live:
; IA16:       cmpw
; IA16:       sbbw
; IA16:       ret

; Signed comparisons need the general path. The live-flags case may still use
; SBB to store the boolean, but must recompare before branching. JAE targets the
; not-less block (which returns zero); the fallthrough less block returns one.
; IA16-LABEL: slt:
; IA16-NOT:   sbbw
; IA16:       movb $0, %ah
; IA16-LABEL: ult_live_flags:
; IA16:       cmpw [[B:%[a-z]+]], [[A:%[a-z]+]]
; IA16-NEXT:  sbbw [[MASK:%[a-z]+]], [[MASK]]
; IA16-NEXT:  negw [[MASK]]
; IA16-NEXT:  cmpw [[B]], [[A]]
; IA16-NEXT:  movw [[MASK]], ({{.*}})
; IA16-NEXT:  jae [[NOTLESS:.LBB[0-9]+_[0-9]+]]
; IA16:       movw $1, [[RET:%[a-z]+]]
; IA16-NEXT:  jmp [[DONE:.LBB[0-9]+_[0-9]+]]
; IA16:       [[NOTLESS]]:
; IA16-NEXT:  xorw [[RET]], [[RET]]
; IA16:       [[DONE]]:
; IA16:       retw

; The same feature is unavailable on generic i386 code generation.
; I386-LABEL: ne0:
; I386:       setne
; I386-LABEL: ult:
; I386:       setb
; I386-LABEL: slt:
; I386:       setl
