; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s

module asm "# asm_visible"

@table = internal global [16 x i16] zeroinitializer, align 2
@callback_slot = internal global ptr addrspace(1) @indirect_entry, align 2
@irq_helper_alias = internal alias i16 (i16), ptr addrspace(1) @alias_entry

; All of these bodies need BX and CX for their loop. The save instructions are
; therefore an observable indication that the helper kept its old contract.
define internal fastcc i16 @safe_helper(i16 %n) {
entry:
  br label %loop
loop:
  %i = phi i16 [ 0, %entry ], [ %next, %body ]
  %acc = phi i16 [ 0, %entry ], [ %sum, %body ]
  %done = icmp eq i16 %i, %n
  br i1 %done, label %exit, label %body
body:
  %ptr = getelementptr [16 x i16], ptr @table, i16 0, i16 %i
  %value = load i16, ptr %ptr, align 2
  %sum = add i16 %acc, %value
  %next = add i16 %i, 1
  br label %loop
exit:
  ret i16 %acc
}

define fastcc i16 @safe_live(i16 %n, i16 %unused, i16 %keep) {
  %result = call fastcc i16 @safe_helper(i16 %n)
  %sum = add i16 %result, %keep
  ret i16 %sum
}

define internal fastcc i16 @alias_descendant(i16 %n) {
entry:
  br label %loop
loop:
  %i = phi i16 [ 0, %entry ], [ %next, %body ]
  %acc = phi i16 [ 0, %entry ], [ %sum, %body ]
  %done = icmp eq i16 %i, %n
  br i1 %done, label %exit, label %body
body:
  %ptr = getelementptr [16 x i16], ptr @table, i16 0, i16 %i
  %value = load i16, ptr %ptr, align 2
  %sum = add i16 %acc, %value
  %next = add i16 %i, 1
  br label %loop
exit:
  ret i16 %acc
}

define internal fastcc i16 @alias_entry(i16 %n) {
  %result = call fastcc i16 @alias_descendant(i16 %n)
  ret i16 %result
}

define internal fastcc i16 @indirect_descendant(i16 %n) {
entry:
  br label %loop
loop:
  %i = phi i16 [ 0, %entry ], [ %next, %body ]
  %acc = phi i16 [ 0, %entry ], [ %sum, %body ]
  %done = icmp eq i16 %i, %n
  br i1 %done, label %exit, label %body
body:
  %ptr = getelementptr [16 x i16], ptr @table, i16 0, i16 %i
  %value = load i16, ptr %ptr, align 2
  %sum = add i16 %acc, %value
  %next = add i16 %i, 1
  br label %loop
exit:
  ret i16 %acc
}

define internal fastcc i16 @indirect_entry(i16 %n) {
  %result = call fastcc i16 @indirect_descendant(i16 %n)
  ret i16 %result
}

define internal fastcc i16 @"\01asm_visible"(i16 %n) {
entry:
  br label %loop
loop:
  %i = phi i16 [ 0, %entry ], [ %next, %body ]
  %acc = phi i16 [ 0, %entry ], [ %sum, %body ]
  %done = icmp eq i16 %i, %n
  br i1 %done, label %exit, label %body
body:
  %ptr = getelementptr [16 x i16], ptr @table, i16 0, i16 %i
  %value = load i16, ptr %ptr, align 2
  %sum = add i16 %acc, %value
  %next = add i16 %i, 1
  br label %loop
exit:
  ret i16 %acc
}

define fastcc i16 @asm_live(i16 %n, i16 %unused, i16 %keep) {
  %result = call fastcc i16 @"\01asm_visible"(i16 %n)
  %sum = add i16 %result, %keep
  ret i16 %sum
}

define internal fastcc i16 @attribute_mismatch(i16 noundef %n) {
  %result = add i16 %n, 1
  ret i16 %result
}

define fastcc i16 @attribute_live(i16 %n, i16 %unused, i16 %keep) {
  %result = call fastcc i16 @attribute_mismatch(i16 %n)
  %sum = add i16 %result, %keep
  ret i16 %sum
}

define internal fastcc i16 @callingconv_mismatch(i16 %n) {
  %result = add i16 %n, 1
  ret i16 %result
}

define fastcc i16 @callingconv_live(i16 %n, i16 %unused, i16 %keep) {
  %cc = call x86_watcallcc i16 @callingconv_mismatch(i16 %n)
  %result = add i16 %keep, %cc
  ret i16 %result
}

define x86_intrcc void @interrupt_root() {
  %fp = load ptr addrspace(1), ptr @callback_slot, align 2
  %indirect = call fastcc i16 %fp(i16 1)
  %alias = call fastcc i16 @irq_helper_alias(i16 %indirect)
  ret void
}

; The ordinary helper is eligible. A value-only noundef mismatch does not
; change the machine ABI. Descendants of the alias call, descendants of the
; address-taken target discovered through the interrupt's indirect call, and
; the module-assembly-visible function keep the old FastCC saves.
; CHECK-LABEL: safe_helper:
; CHECK-NOT:   pushw %bx
; CHECK-NOT:   pushw %cx
; CHECK:       retw
; CHECK-LABEL: safe_live:
; CHECK:       movw %bx, %si
; CHECK:       callw safe_helper
; CHECK:       addw %si, %ax
; CHECK-LABEL: alias_descendant:
; CHECK:       pushw %bx
; CHECK:       pushw %cx
; CHECK:       retw
; CHECK-LABEL: indirect_descendant:
; CHECK:       pushw %bx
; CHECK:       pushw %cx
; CHECK:       retw
; CHECK-LABEL: asm_visible:
; CHECK:       pushw %bx
; CHECK:       pushw %cx
; CHECK:       retw
; CHECK-LABEL: asm_live:
; CHECK-NOT:   movw %bx, %si
; CHECK:       callw asm_visible
; CHECK-NOT:   movw %bx, %si
; CHECK:       addw %bx, %ax
; CHECK-LABEL: attribute_live:
; CHECK:       movw %bx, %si
; CHECK:       callw attribute_mismatch
; CHECK:       addw %si, %ax
; CHECK-LABEL: callingconv_live:
; CHECK-NOT:   movw %bx, %si
; CHECK:       callw callingconv_mismatch
; CHECK-NOT:   movw %bx, %si
; CHECK:       addw %bx, %ax
