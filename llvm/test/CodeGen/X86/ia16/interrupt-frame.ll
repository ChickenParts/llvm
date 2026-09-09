; RUN: opt -passes="default<O2>" -S < %s | FileCheck %s --check-prefix=OPT
; RUN: llc -mtriple=ia16 -mcpu=8086 -O0 < %s | FileCheck %s --check-prefixes=CHECK,O0
; RUN: llc -mtriple=ia16 -mcpu=8086 -O2 < %s | FileCheck %s --check-prefixes=CHECK,O2

target triple = "ia16-pc-msdos"

; The hardware frame starts at entry SS:SP, not a cdecl argument slot.
; With BP established after saving old BP, FLAGS must be at BP+6.
define x86_intrcc void @handler(ptr addrspace(2) byref([3 x i16]) %frame) {
; CHECK-LABEL: handler:
; O0: movb 6(%bp), [[FLAGS:%[a-d]l]]
; O0-NEXT: andb $-2, [[FLAGS]]
; O0-NEXT: movb [[FLAGS]], 6(%bp)
; O2: andb $-2, 6(%bp)
; CHECK: iretw
  %flags = getelementptr i16, ptr addrspace(2) %frame, i16 2
  %old = load i16, ptr addrspace(2) %flags, align 2
  %new = and i16 %old, -2
  store i16 %new, ptr addrspace(2) %flags, align 2
  ret void
}

; OPT-LABEL: define x86_intrcc void @handler(
; OPT: store i16 {{.*}}, ptr addrspace(2)
