; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O1 -verify-machineinstrs < %s | FileCheck %s
; The bool result is returned in CF, not AX, and materialized without SETcc.

define x86_watcallcc i1 @carry_result(i16 %v) #0 {
; CHECK-LABEL: carry_result:
; CHECK: {{negw|subw|cmpw}}
; CHECK: {{l?retw}}
  %r = icmp ne i16 %v, 0
  ret i1 %r
}

declare x86_watcallcc i1 @carry_external(i16) #0

define i1 @carry_caller(i16 %v) {
; CHECK-LABEL: carry_caller:
; CHECK: {{l?callw.*carry_external}}
; CHECK: jb
  %r = call x86_watcallcc i1 @carry_external(i16 %v) #0
  ret i1 %r
}
attributes #0 = { "watcom_value_cf"="bool" }

define x86_watcallcc i1 @carry_stack(i16 %v) #0 {
; CHECK-LABEL: carry_stack:
; CHECK: negw
; CHECK-NEXT: negw
; CHECK-NOT: {{addw|subw|cmpw|xorw|andw|orw|negw|shlw|shrw}}
; CHECK: {{l?retw}}
  %slot = alloca i16, addrspace(2)
  store volatile i16 %v, ptr addrspace(2) %slot
  %x = load volatile i16, ptr addrspace(2) %slot
  %r = icmp ne i16 %x, 0
  ret i1 %r
}

declare i1 @stack_external(i16) #0

define i1 @stack_caller(i16 %v, i16 %n) {
; CHECK-LABEL: stack_caller:
; CHECK: {{l?callw.*stack_external}}
; CHECK: jb
; CHECK: addw $2, %sp
  %p = alloca i8, i16 %n, addrspace(2)
  store volatile i8 1, ptr addrspace(2) %p
  %r = call i1 @stack_external(i16 %v) #0
  ret i1 %r
}

define x86_watcallcc i32 @ax_cf_callee(i16 %ax, i1 %carry) #1 {
; CHECK-LABEL: ax_cf_callee:
; CHECK: negw
; CHECK-NEXT: negw
; CHECK-NOT: {{addw|subw|cmpw|xorw|andw|orw|negw|shlw|shrw}}
; CHECK: {{l?retw}}
  %a = zext i16 %ax to i32
  %c = zext i1 %carry to i32
  %high = shl i32 %c, 16
  %r = or i32 %a, %high
  ret i32 %r
}

declare x86_watcallcc i32 @ax_cf_external() #1

define i32 @ax_cf_caller() {
; CHECK-LABEL: ax_cf_caller:
; CHECK: {{l?callw.*ax_cf_external}}
; CHECK: jb
  %r = call x86_watcallcc i32 @ax_cf_external() #1
  ret i32 %r
}
attributes #1 = { "watcom_value_cf"="axcf" }

define x86_watcallcc i32 @ax_ffff_cf_set() #1 {
; CHECK-LABEL: ax_ffff_cf_set:
; CHECK: movw $1, %cx
; CHECK: movw $-1, %ax
; CHECK: negw %cx
; CHECK-NEXT: negw %cx
; CHECK-NOT: {{addw|subw|cmpw|xorw|andw|orw|negw|shlw|shrw}}
; CHECK: {{l?retw}}
  ret i32 131071
}

define x86_watcallcc i32 @ax_ffff_cf_clear() #1 {
; CHECK-LABEL: ax_ffff_cf_clear:
; CHECK: xorw %cx, %cx
; CHECK: movw $-1, %ax
; CHECK: negw %cx
; CHECK-NEXT: negw %cx
; CHECK-NOT: {{addw|subw|cmpw|xorw|andw|orw|negw|shlw|shrw}}
; CHECK: {{l?retw}}
  ret i32 65535
}

define x86_watcallcc i1 @preserved_false() #2 {
; CHECK-LABEL: preserved_false:
; CHECK: negw
; CHECK-NEXT: negw
; CHECK-NOT: {{addw|subw|cmpw|xorw|andw|orw|negw|shlw|shrw}}
; CHECK: {{l?retw}}
  ret i1 false
}

define x86_watcallcc i1 @preserved_true() #2 {
; CHECK-LABEL: preserved_true:
; CHECK: negw
; CHECK-NEXT: negw
; CHECK-NOT: {{addw|subw|cmpw|xorw|andw|orw|negw|shlw|shrw}}
; CHECK: {{l?retw}}
  ret i1 true
}
attributes #2 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="" "watcom_value_cf"="bool" }
