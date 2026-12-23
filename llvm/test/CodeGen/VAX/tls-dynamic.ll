; RUN: llc -mtriple=vax-unknown-elf -relocation-model=pic -verify-machineinstrs %s -o - | FileCheck %s

@t = external thread_local global i32
@hidden = internal thread_local(initialexec) global i32 17
@array = thread_local global [4 x i32] zeroinitializer

declare void @callee(ptr, ptr, ptr)

define void @arguments() {
  call void @callee(ptr @t, ptr @hidden, ptr getelementptr ([4 x i32], ptr @array, i32 0, i32 3))
  ret void
}
; CHECK-LABEL: arguments:
; CHECK: movab array@TLSGD32,
; CHECK: calls $1, __tls_get_addr@PLT32
; CHECK: movab t@TLSGD32,
; CHECK: calls $1, __tls_get_addr@PLT32
; CHECK: jsb __vax_read_tp
; CHECK: addl3 %r0, hidden@GOTTPREL32,
; CHECK: calls $3, callee@PLT32
