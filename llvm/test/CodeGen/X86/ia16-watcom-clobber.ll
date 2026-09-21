; RUN: llc -mtriple=ia16-pc-msdos -stop-after=finalize-isel -verify-machineinstrs -o - %s | FileCheck %s
;
; Calls own separate masks. Clearing SI also clears its byte aliases, composes
; with no_callee_saved_registers, and leaves subsequent ordinary calls intact.
; CHECK-LABEL: name: masks
; CHECK: CALLpcrel16 @ordinary, CustomRegMask($bh,$bl,$bp,$bph,$bpl,$bx,$di,$dih,$dil,$si,$sih,$sil),
; CHECK: CALLpcrel16 @modified, CustomRegMask($bh,$bl,$bp,$bph,$bpl,$bx,$di,$dih,$dil),
; CHECK: CALLpcrel16 @nothing, CustomRegMask(),
; CHECK: CALLpcrel16 @both, CustomRegMask(),
; CHECK: CALLpcrel16 @ordinary, CustomRegMask($bh,$bl,$bp,$bph,$bpl,$bx,$di,$dih,$dil,$si,$sih,$sil),

target triple = "ia16-pc-msdos"

define void @masks() addrspace(1) {
  call addrspace(1) void @ordinary()
  call addrspace(1) void @modified() #0
  call addrspace(1) void @nothing() #1
  call addrspace(1) void @both() #2
  call addrspace(1) void @ordinary()
  ret void
}

declare void @ordinary() addrspace(1)
declare void @modified() addrspace(1)
declare void @nothing() addrspace(1)
declare void @both() addrspace(1)

attributes #0 = { "watcom_modify_si" }
attributes #1 = { "no_callee_saved_registers" }
attributes #2 = { "watcom_modify_si" "no_callee_saved_registers" }
