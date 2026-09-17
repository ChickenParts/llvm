; RUN: llc -mtriple=vax-unknown-elf -asm-verbose=false < %s | FileCheck %s

; Loads/stores, global addresses, sign/zero extension.

@glob = global i32 0

define i32 @loads(ptr %p, i32 %i) {
; CHECK-LABEL: loads:
; CHECK: movl
entry:
  %a = getelementptr i32, ptr %p, i32 %i
  %v = load i32, ptr %a
  ret i32 %v
}

define void @stores(ptr %p, i32 %i, i32 %v) {
; CHECK-LABEL: stores:
; CHECK: movl
entry:
  %a = getelementptr i32, ptr %p, i32 %i
  store i32 %v, ptr %a
  ret void
}

define i32 @getg() {
; CHECK-LABEL: getg:
; CHECK: movl {{.*}}glob
entry:
  %v = load i32, ptr @glob
  ret i32 %v
}

define void @setg(i32 %v) {
; CHECK-LABEL: setg:
; CHECK: movl {{.*}}glob
entry:
  store i32 %v, ptr @glob
  ret void
}

define i32 @sx(i8 %c) {
; CHECK-LABEL: sx:
; CHECK: cvtbl
entry:
  %v = sext i8 %c to i32
  ret i32 %v
}

define i32 @zx(i8 %c) {
; CHECK-LABEL: zx:
; CHECK: movzbl
entry:
  %v = zext i8 %c to i32
  ret i32 %v
}

define i32 @sx16(i16 %c) {
; CHECK-LABEL: sx16:
; CHECK: cvtwl
entry:
  %v = sext i16 %c to i32
  ret i32 %v
}

define i32 @zx16(i16 %c) {
; CHECK-LABEL: zx16:
; CHECK: movzwl
entry:
  %v = zext i16 %c to i32
  ret i32 %v
}
