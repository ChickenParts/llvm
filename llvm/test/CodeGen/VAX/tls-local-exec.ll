; RUN: llc -mtriple=vax-unknown-elf -relocation-model=static -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=vax-unknown-elf -relocation-model=static -verify-machineinstrs -filetype=obj %s -o %t.o
; RUN: llvm-readobj -r -s %t.o | FileCheck %s --check-prefix=OBJ

@t = thread_local global i32 0, align 4
@ext = external thread_local global i32

define i32 @load() {
  %v = load i32, ptr @t
  ret i32 %v
}
; CHECK-LABEL: load:
; CHECK: jsb __vax_read_tp
; CHECK: addl3 %r0, $t@TPREL32,

define void @store(i32 %v) {
  store i32 %v, ptr @ext
  ret void
}
; CHECK-LABEL: store:
; CHECK: jsb __vax_read_tp
; CHECK: addl3 %r0, $ext@TPREL32,

define ptr @addr() {
  ret ptr @ext
}
; CHECK-LABEL: addr:
; CHECK: jsb __vax_read_tp
; CHECK: addl3 %r0, $ext@TPREL32,

; OBJ: R_VAX_PC32 __vax_read_tp
; OBJ-NEXT: {{.*}}R_VAX_TPREL32 t
; OBJ: R_VAX_TPREL32 ext
; OBJ: Name: __vax_read_tp
; OBJ: STV_HIDDEN
; OBJ: Name: ext
; OBJ: Type: TLS
