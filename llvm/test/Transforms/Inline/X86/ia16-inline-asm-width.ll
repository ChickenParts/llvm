; RUN: opt -passes=inline -S < %s | FileCheck %s --check-prefix=INLINE
; RUN: opt -passes=always-inline -S < %s | FileCheck %s --check-prefix=ALWAYS

; IA16 inline asm can preserve either 16-bit or 32-bit GPRs. A 16-bit callee
; with inline asm must not be inlined into a 386-capable caller, even when the
; callee is marked alwaysinline. Same-width asm and cross-width callees with no
; inline asm remain eligible for inlining.

target triple = "ia16-unknown-none-elf"

define void @caller_386_to_8086_asm() "target-cpu"="i386" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" {
; INLINE-LABEL: define void @caller_386_to_8086_asm()
; INLINE-NEXT: call addrspace(1) void @callee_8086_asm()
; INLINE-NEXT: ret void
; ALWAYS-LABEL: define void @caller_386_to_8086_asm()
; ALWAYS-NEXT: call addrspace(1) void @callee_8086_asm()
; ALWAYS-NEXT: ret void
  call void @callee_8086_asm()
  ret void
}

define void @caller_same_width() "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" {
; INLINE-LABEL: define void @caller_same_width()
; INLINE-NOT: call addrspace(1) void @callee_8086_asm()
; INLINE: call addrspace(0) void asm sideeffect "pushw %ax; popw %ax", ""()
; INLINE-NEXT: ret void
; ALWAYS-LABEL: define void @caller_same_width()
; ALWAYS-NOT: call addrspace(1) void @callee_8086_asm()
; ALWAYS: call addrspace(0) void asm sideeffect "pushw %ax; popw %ax", ""()
; ALWAYS-NEXT: ret void
  call void @callee_8086_asm()
  ret void
}

define void @caller_386_to_8086_noasm() "target-cpu"="i386" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" {
; INLINE-LABEL: define void @caller_386_to_8086_noasm()
; INLINE-NOT: call addrspace(1) void @callee_8086_noasm()
; INLINE-NEXT: ret void
; ALWAYS-LABEL: define void @caller_386_to_8086_noasm()
; ALWAYS-NOT: call addrspace(1) void @callee_8086_noasm()
; ALWAYS-NEXT: ret void
  call void @callee_8086_noasm()
  ret void
}

define internal void @callee_8086_asm() alwaysinline "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" {
  call void asm sideeffect "pushw %ax; popw %ax", ""()
  ret void
}

define internal void @callee_8086_noasm() alwaysinline "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" {
  ret void
}
