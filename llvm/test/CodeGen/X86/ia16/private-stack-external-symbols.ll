; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O0 -verify-machineinstrs < %s | FileCheck %s
; Clang can emit the private stack names only as function attributes, with no
; corresponding IR global declarations. Pseudo expansion must retain addends.
target triple = "ia16-pc-msdos"
define x86_ia16_far_callbackcc void @callback() addrspace(6) #0 { ret void }
attributes #0 = { nounwind "ia16-private-stack" "ia16-private-stack-bottom"="bottom" "ia16-private-stack-top"="top" "ia16-private-stack-scratch"="scratch" }
; CHECK: movw %ax, %cs:scratch+4
; CHECK: movw %ax, %cs:scratch+10
; CHECK: lretw
