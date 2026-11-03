; RUN: llc -mtriple=m68k-unknown-linux-gnu < %s | FileCheck %s --check-prefix=ELF
; RUN: llc -mtriple=m68k-next-nextstep < %s | FileCheck %s --check-prefix=NEXT
;
; M68k uses flat pointers for LLVM address spaces. Casts preserve their bits,
; including pointers originating in a stack slot, a global, or an argument.

@global = external global i32
@other = external addrspace(1) global i32

declare void @sink(ptr addrspace(1), ptr)

define void @stack() {
; ELF-LABEL: stack:
; ELF: lea (8,%sp), %a0
; ELF-NEXT: move.l %a0, (4,%sp)
; ELF-NEXT: move.l %a0, (%sp)
; ELF: jsr
; NEXT-LABEL: _stack:
; NEXT: lea (8,%sp), %a0
; NEXT-NEXT: move.l %a0, (4,%sp)
; NEXT-NEXT: move.l %a0, (%sp)
; NEXT: jsr
  %p = alloca i32, align 4
  %q = addrspacecast ptr %p to ptr addrspace(1)
  call void @sink(ptr addrspace(1) %q, ptr %p)
  ret void
}

define ptr addrspace(1) @to_as1(ptr %p) {
; ELF-LABEL: to_as1:
; ELF: move.l (4,%sp), %a0
; ELF-NEXT: rts
; NEXT-LABEL: _to_as1:
; NEXT: move.l (4,%sp), %d0
; NEXT-NEXT: rts
  %q = addrspacecast ptr %p to ptr addrspace(1)
  ret ptr addrspace(1) %q
}

define ptr @from_as1(ptr addrspace(1) %p) {
; ELF-LABEL: from_as1:
; ELF: move.l (4,%sp), %a0
; ELF-NEXT: rts
; NEXT-LABEL: _from_as1:
; NEXT: move.l (4,%sp), %d0
; NEXT-NEXT: rts
  %q = addrspacecast ptr addrspace(1) %p to ptr
  ret ptr %q
}

define ptr addrspace(2) @between_nondefault(ptr addrspace(1) %p) {
; ELF-LABEL: between_nondefault:
; ELF: move.l (4,%sp), %a0
; ELF-NEXT: rts
; NEXT-LABEL: _between_nondefault:
; NEXT: move.l (4,%sp), %d0
; NEXT-NEXT: rts
  %q = addrspacecast ptr addrspace(1) %p to ptr addrspace(2)
  ret ptr addrspace(2) %q
}

define ptr addrspace(1) @global_to_as1() {
; ELF-LABEL: global_to_as1:
; ELF: global
; NEXT-LABEL: _global_to_as1:
; NEXT: _global
  ret ptr addrspace(1) addrspacecast (ptr @global to ptr addrspace(1))
}

define ptr @global_from_as1() {
; ELF-LABEL: global_from_as1:
; ELF: other
; NEXT-LABEL: _global_from_as1:
; NEXT: _other
  ret ptr addrspacecast (ptr addrspace(1) @other to ptr)
}
