; RUN: llc -mtriple=vax -relocation-model=static -verify-machineinstrs < %s | FileCheck %s
;
; CALLS arguments are at AP+4, not at FP. Memory operands must dereference
; their base; frame-index elimination must not create post-RA virtual regs.

define i32 @argument(i32 %a) {
; CHECK-LABEL: argument:
; CHECK: movl 4(%ap), %r0
; CHECK-NEXT: ret
  ret i32 %a
}

define i32 @subtract(i32 %a, i32 %b) {
; CHECK-LABEL: subtract:
; CHECK: movl 4(%ap), [[A:%r[0-9]+]]
; CHECK: movl 8(%ap), [[B:%r[0-9]+]]
; CHECK: subl3 [[B]], [[A]], %r0
  %r = sub i32 %a, %b
  ret i32 %r
}

define i32 @choose_signed(i32 %a, i32 %b) {
; CHECK-LABEL: choose_signed:
; CHECK: cmpl
; CHECK-NEXT: bgeq
; CHECK-NEXT: jmp
  %c = icmp slt i32 %a, %b
  %r = select i1 %c, i32 %a, i32 %b
  ret i32 %r
}

define i32 @choose_unsigned(i32 %a, i32 %b) {
; CHECK-LABEL: choose_unsigned:
; CHECK: cmpl
; CHECK-NEXT: bcc
; CHECK-NEXT: jmp
  %c = icmp ult i32 %a, %b
  %r = select i1 %c, i32 %a, i32 %b
  ret i32 %r
}

define i32 @local_slot(i32 %a) {
; CHECK-LABEL: local_slot:
; CHECK: subl2 $4, %sp
; CHECK: movl 4(%ap),
; CHECK: movl {{%r[0-9]+}}, -4(%fp)
; CHECK: movl -4(%fp),
; CHECK: ret
  %slot = alloca i32, align 4
  %v = add i32 %a, 3
  store volatile i32 %v, ptr %slot, align 4
  %x = load volatile i32, ptr %slot, align 4
  %r = add i32 %x, 4
  ret i32 %r
}

define i32 @indirect_load(ptr %p) {
; CHECK-LABEL: indirect_load:
; CHECK: movl 4(%ap), [[PTR:%r[0-9]+]]
; CHECK: movl 0([[PTR]]), %r0
  %x = load i32, ptr %p, align 4
  ret i32 %x
}

define ptr @frame_address() noinline optnone {
; CHECK-LABEL: frame_address:
; CHECK: subl2 $4, %sp
; CHECK: movab -4(%fp), %r0
  %slot = alloca i32, align 4
  ret ptr %slot
}

define void @indirect_store(ptr %p, i32 %v) {
; CHECK-LABEL: indirect_store:
; CHECK: movl 4(%ap), [[BASE:%r[0-9]+]]
; CHECK: movl {{%r[0-9]+}}, 12([[BASE]])
  %q = getelementptr i32, ptr %p, i32 3
  store i32 %v, ptr %q, align 4
  ret void
}

define i32 @select_eq(i32 %a, i32 %b) {
; CHECK-LABEL: select_eq:
; CHECK: cmpl
; CHECK: ret
  %c = icmp eq i32 %a, %b
  %r = select i1 %c, i32 41, i32 73
  ret i32 %r
}

define i32 @select_ne(i32 %a, i32 %b) {
; CHECK-LABEL: select_ne:
; CHECK: cmpl
; CHECK: ret
  %c = icmp ne i32 %a, %b
  %r = select i1 %c, i32 41, i32 73
  ret i32 %r
}

define i32 @select_sle(i32 %a, i32 %b) {
; CHECK-LABEL: select_sle:
; CHECK: cmpl
; CHECK: ret
  %c = icmp sle i32 %a, %b
  %r = select i1 %c, i32 41, i32 73
  ret i32 %r
}

define i32 @select_sgt(i32 %a, i32 %b) {
; CHECK-LABEL: select_sgt:
; CHECK: cmpl
; CHECK: ret
  %c = icmp sgt i32 %a, %b
  %r = select i1 %c, i32 41, i32 73
  ret i32 %r
}

define i32 @select_sge(i32 %a, i32 %b) {
; CHECK-LABEL: select_sge:
; CHECK: cmpl
; CHECK: ret
  %c = icmp sge i32 %a, %b
  %r = select i1 %c, i32 41, i32 73
  ret i32 %r
}

define i32 @select_ule(i32 %a, i32 %b) {
; CHECK-LABEL: select_ule:
; CHECK: cmpl
; CHECK: ret
  %c = icmp ule i32 %a, %b
  %r = select i1 %c, i32 41, i32 73
  ret i32 %r
}

define i32 @select_ugt(i32 %a, i32 %b) {
; CHECK-LABEL: select_ugt:
; CHECK: cmpl
; CHECK: ret
  %c = icmp ugt i32 %a, %b
  %r = select i1 %c, i32 41, i32 73
  ret i32 %r
}

define i32 @select_uge(i32 %a, i32 %b) {
; CHECK-LABEL: select_uge:
; CHECK: cmpl
; CHECK: ret
  %c = icmp uge i32 %a, %b
  %r = select i1 %c, i32 41, i32 73
  ret i32 %r
}

@global_slot = external global i32
define i32 @global_load() {
; CHECK-LABEL: global_load:
; CHECK: movl global_slot, %r0
  %v = load i32, ptr @global_slot, align 4
  ret i32 %v
}
