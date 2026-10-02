; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-next-nextstep -o - %s | FileCheck %s
; RUN: llc -O1 -verify-machineinstrs -mtriple=m68k-next-nextstep -o - %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-next-nextstep -o - %s | FileCheck %s
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-unknown-elf -filetype=obj -o - %s | llvm-objdump -d - | FileCheck --check-prefix=OBJ %s

; This is the shape used to inspect a status-register bit after a shift.
; M68k's register-direct BTST immediate form must retain the bit number as an
; immediate all the way through instruction selection.
define i32 @test_bit_12(i32 %value) {
entry:
  %shifted = lshr i32 %value, 12
  %bit = and i32 %shifted, 1
  %set = icmp ne i32 %bit, 0
  br i1 %set, label %taken, label %not_taken

taken:
  ret i32 1

not_taken:
  ret i32 0
}

define i32 @test_variable_bit(i32 %value, i32 %bitno) {
entry:
  %shifted = lshr i32 %value, %bitno
  %bit = and i32 %shifted, 1
  %set = icmp ne i32 %bit, 0
  br i1 %set, label %taken, label %not_taken

taken:
  ret i32 1

not_taken:
  ret i32 0
}

; CHECK-LABEL: test_bit_12:
; CHECK: btst #12, %d0
; CHECK: beq

; CHECK-LABEL: test_variable_bit:
; CHECK: btst %d{{[0-7]}}, %d{{[0-7]}}
; CHECK: beq

; OBJ: 08 00 00 0c{{.*}}btst{{.*}}#12, %d0
; OBJ: 03 00{{.*}}btst{{.*}}%d1, %d0
