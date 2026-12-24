; REQUIRES: x86-registered-target
; RUN: opt -S -passes=declare-runtime-libcalls -mtriple=ia16-pc-msdos < %s | FileCheck --check-prefix=IA16 %s
; RUN: opt -S -passes=declare-runtime-libcalls -mtriple=i386-unknown-linux-gnu < %s | FileCheck --check-prefix=X86 %s

; The compact helper is provided by the IA16 compiler-rt runtime only.
; IA16: declare i16 @__popcounthi2(i16) addrspace(1)
; X86: declare i32 @__popcountdi2(i64)
; X86-NOT: @__popcounthi2
; X86: declare i32 @__popcountsi2(i32)

define void @f() {
  ret void
}
