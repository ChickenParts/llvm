; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -stop-after=codegenprepare -o - %s | FileCheck %s
;
; CodeGenPrepare must accept an opaque far address as its base-register fallback
; without folding offsets/scales into a flat native addressing mode. These
; cross-block accesses model ChickenDOS's MCB and XMS backend memory operations.

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"

define i16 @read_far(i32 %packed, i1 %valid) {
; CHECK-LABEL: define i16 @read_far(
; CHECK: %address = inttoptr i32 %packed to ptr addrspace(3)
; CHECK: %field = getelementptr i8, ptr addrspace(3) %address, i32 3
; CHECK: load i16, ptr addrspace(3) %field
entry:
  %address = inttoptr i32 %packed to ptr addrspace(3)
  %field = getelementptr i8, ptr addrspace(3) %address, i32 3
  br i1 %valid, label %read, label %exit
read:
  %value = load i16, ptr addrspace(3) %field, align 1
  ret i16 %value
exit:
  ret i16 0
}

define i16 @read_huge(ptr addrspace(4) %address) {
; CHECK-LABEL: define i16 @read_huge(
; CHECK: load i16, ptr addrspace(4) %address
  %value = load i16, ptr addrspace(4) %address, align 2
  ret i16 %value
}

define i16 @read_far_code(ptr addrspace(6) %address) {
; CHECK-LABEL: define i16 @read_far_code(
; CHECK: load i16, ptr addrspace(6) %address
  %value = load i16, ptr addrspace(6) %address, align 2
  ret i16 %value
}
