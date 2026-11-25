; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -enable-new-pm=0 -verify-machineinstrs < %s | FileCheck %s

; Repeated stores through a far pointer keep the same segment in ES while the
; 16-bit offset and stored value change.
declare void @llvm.x86.far.store.i16(i16, i16, i16)
declare void @llvm.x86.int(i8 immarg)
declare void @unknown_call()

define void @two_stores_same_segment(i16 %segment, i16 %off0, i16 %off1,
                                     i16 %val0, i16 %val1) {
; CHECK-LABEL: two_stores_same_segment:
; CHECK:       movw %dx, %es
; CHECK:       movw %cx, %es:(%si)
; CHECK-NOT:   movw %dx, %es
; CHECK:       movw %ax, %es:(%bx)
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %off0, i16 %val0)
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %off1, i16 %val1)
  ret void
}

; The ES value established in one block remains valid on a linear successor.
define void @linear_successor(i1 %cond, i16 %segment, i16 %off0, i16 %off1,
                              i16 %val0, i16 %val1) {
; CHECK-LABEL: linear_successor:
; CHECK-COUNT-1: movw {{.*}}, %es{{$}}
; CHECK-NOT:    movw {{.*}}, %es{{$}}
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %off0, i16 %val0)
  br i1 %cond, label %next, label %exit

next:
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %off1, i16 %val1)
  br label %exit

exit:
  ret void
}

define void @reload_after_interrupt(i16 %segment, i16 %off0, i16 %off1,
                                    i16 %val0, i16 %val1) {
; CHECK-LABEL: reload_after_interrupt:
; CHECK:       movw [[SEG:%[a-z]+]], %es
; CHECK:       movw {{.*}}, %es:
; CHECK:       int $33
; CHECK:       movw [[SEG]], %es
; CHECK:       movw {{.*}}, %es:
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %off0, i16 %val0)
  call void @llvm.x86.int(i8 33)
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %off1, i16 %val1)
  ret void
}

define void @reload_after_call(i16 %segment, i16 %off0, i16 %off1,
                               i16 %val0, i16 %val1) {
; CHECK-LABEL: reload_after_call:
; CHECK:       movw {{.*}}, %es
; CHECK:       movw {{.*}}, %es:
; CHECK:       callw unknown_call
; CHECK:       movw {{.*}}, %es
; CHECK:       movw {{.*}}, %es:
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %off0, i16 %val0)
  call void @unknown_call()
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %off1, i16 %val1)
  ret void
}

define void @reload_after_inline_asm(i16 %segment, i16 %off0, i16 %off1,
                                    i16 %val0, i16 %val1) {
; CHECK-LABEL: reload_after_inline_asm:
; CHECK:       movw {{.*}}, %es
; CHECK:       movw {{.*}}, %es:
; CHECK:       #APP
; CHECK:       #NO_APP
; CHECK:       movw {{.*}}, %es
; CHECK:       movw {{.*}}, %es:
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %off0, i16 %val0)
  call void asm sideeffect "", "~{es}"()
  call void @llvm.x86.far.store.i16(i16 %segment, i16 %off1, i16 %val1)
  ret void
}
