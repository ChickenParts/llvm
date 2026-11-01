; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -code-model=large -relocation-model=pic -verify-machineinstrs < %s | FileCheck %s

@buf = global [64 x i8] zeroinitializer
@local = internal global i32 0
@hidden = hidden global i32 0

define ptr @address() {
; CHECK-LABEL: address:
; CHECK: move.l #buf@GOTOFF, [[OFF:%d[0-7]]]
; CHECK: move.l (0,{{%a[0-7]}},[[OFF]]), %a0
  ret ptr @buf
}

define ptr @address_offset() {
; CHECK-LABEL: address_offset:
; CHECK: move.l #buf@GOTOFF, [[OFF:%d[0-7]]]
; CHECK: moveq #3, [[ADD:%d[0-7]]]
; CHECK: add.l (0,{{%a[0-7]}},[[OFF]]), [[ADD]]
  ret ptr getelementptr ([64 x i8], ptr @buf, i32 0, i32 3)
}

define ptr @local_address() {
; CHECK-LABEL: local_address:
; CHECK: move.l #local@GOTOFF, [[OFF:%d[0-7]]]
; CHECK: move.l (0,{{%a[0-7]}},[[OFF]]), %a0
  ret ptr @local
}

define ptr @hidden_address() {
; CHECK-LABEL: hidden_address:
; CHECK: move.l #hidden@GOTOFF, [[OFF:%d[0-7]]]
; CHECK: move.l (0,{{%a[0-7]}},[[OFF]]), %a0
  ret ptr @hidden
}

@external = external global i32

declare void @callee()

define ptr @external_address() {
; CHECK-LABEL: external_address:
; CHECK: move.l #external@GOTOFF, [[OFF:%d[0-7]]]
; CHECK: move.l (0,{{%a[0-7]}},[[OFF]]), %a0
  ret ptr @external
}

define ptr @function_address() {
; CHECK-LABEL: function_address:
; CHECK: move.l #callee@GOTOFF, [[OFF:%d[0-7]]]
; CHECK: move.l (0,{{%a[0-7]}},[[OFF]]), %a0
  ret ptr @callee
}

define void @direct_call() {
; CHECK-LABEL: direct_call:
; CHECK: jsr (callee@PLT,%pc)
  call void @callee()
  ret void
}

define void @call_offset() {
; CHECK-LABEL: call_offset:
; CHECK: move.l #callee@GOTOFF, [[OFF:%d[0-7]]]
; CHECK: moveq #4, [[ADD:%d[0-7]]]
; CHECK: add.l (0,{{%a[0-7]}},[[OFF]]), [[ADD]]
; CHECK: jsr ({{%a[0-7]}})
  call void getelementptr (i8, ptr @callee, i32 4)()
  ret void
}
