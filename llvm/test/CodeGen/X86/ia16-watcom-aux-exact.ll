; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O2 -verify-machineinstrs < %s | FileCheck %s
; exact [ax] preserves the incoming BX argument despite ordinary WatCall's
; implicit argument clobber rule.

declare x86_watcallcc void @exact(i16) #0

define void @caller() {
; CHECK-LABEL: caller:
; CHECK: movw $4660, %bx
; CHECK-NOT: movw %bx, %cx
; CHECK: {{l?callw.*exact}}
; CHECK-NOT: movw %cx, %bx
; CHECK: {{l?retw}}
  %v = call i16 asm sideeffect "movw $$0x1234, $0", "={bx}"()
  call x86_watcallcc void @exact(i16 %v) #0
  call void asm sideeffect "", "{bx}"(i16 %v)
  ret void
}

define x86_watcallcc void @callee(i16 %v) #0 {
; CHECK-LABEL: callee:
; CHECK: pushw %bx
; CHECK: incw %bx
; CHECK: popw %bx
; CHECK: {{l?retw}}
  %r = call i16 asm sideeffect "incw $0", "={bx},0"(i16 %v)
  ret void
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="bx" "watcom_modify_exact"="ax" }

declare x86_watcallcc void @exact_si(i16) #1

define void @caller_si(i16 %x) {
; CHECK-LABEL: caller_si:
; CHECK: movw %si, %{{[a-z]+}}
; CHECK: {{l?callw.*exact_si}}
; CHECK: movw %{{[a-z]+}}, %si
; CHECK: {{l?retw}}
  %v = call i16 asm sideeffect "movw $$0x4321, $0", "={si}"()
  call x86_watcallcc void @exact_si(i16 %x) #1
  call void asm sideeffect "", "{si}"(i16 %v)
  ret void
}

define x86_watcallcc void @callee_si(i16 %v) #1 {
; CHECK-LABEL: callee_si:
; CHECK-NOT: pushw %si
; CHECK: incw %si
; CHECK-NOT: popw %si
; CHECK: {{l?retw}}
  %r = call i16 asm sideeffect "incw $0", "={si},0"(i16 %v)
  ret void
}
attributes #1 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="bx" "watcom_modify_exact"="ax,si" }

declare x86_watcallcc void @exact_none() #2

define void @caller_none() {
; CHECK-LABEL: caller_none:
; CHECK: movw $4660, %ax
; CHECK-NOT: movw %ax,
; CHECK: {{l?callw.*exact_none}}
; CHECK-NOT: movw {{.*}}, %ax
; CHECK: {{l?retw}}
  %v = call i16 asm sideeffect "movw $$0x1234, $0", "={ax}"()
  call x86_watcallcc void @exact_none() #2
  call void asm sideeffect "", "{ax}"(i16 %v)
  ret void
}
attributes #2 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="" }

define x86_watcallcc i16 @exact_identity(i16 %v) #3 {
; CHECK-LABEL: exact_identity:
; CHECK: {{l?retw}}
  ret i16 %v
}
attributes #3 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="ax" "watcom_modify_exact"="" }
