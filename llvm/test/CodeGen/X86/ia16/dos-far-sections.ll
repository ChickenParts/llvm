; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large %s -o - | FileCheck %s --check-prefix=COMDAT
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -filetype=obj %s -o %t.o
; RUN: llvm-readelf -S %t.o | FileCheck %s --check-prefix=OBJECT
;
; Far functions and globals must remain independently placeable in DOS MZ
; segments even without -ffunction-sections/-fdata-sections, including LTO.
target datalayout = "e-m:e-P1-p:32:16-p1:32:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i16:16-i32:16-n8:16-A2-S16"
@far_zero = addrspace(3) global [40000 x i8] zeroinitializer
@far_value = addrspace(3) global i16 42
@near_value = addrspace(2) global i16 7

; CHECK: .section .fartext.first,"ax",@progbits
; CHECK-LABEL: first:
define i16 @first() addrspace(1) {
  ret i16 1
}
; CHECK: .section .fartext.second,"ax",@progbits
; CHECK-LABEL: second:
define i16 @second() addrspace(1) {
  ret i16 2
}
; CHECK: .section .farbss.far_zero,"aw",@nobits
; CHECK: .section .fardata.far_value,"aw",@progbits
; CHECK: .data
; CHECK-LABEL: near_value:
; OBJECT: .fartext.first
; OBJECT: .fartext.second
; OBJECT: .farbss.far_zero
; OBJECT: .fardata.far_value

$inline_far = comdat any
; COMDAT: .section .fartext.inline_far,"axG",@progbits,inline_far,comdat
; COMDAT-LABEL: inline_far:
define linkonce_odr i16 @inline_far() addrspace(1) comdat {
  ret i16 3
}

; Retention and group selection come from the ordinary ELF object policy.
@llvm.used = appending global [1 x ptr] [ptr addrspacecast (ptr addrspace(1) @retained to ptr)], section "llvm.metadata"
; COMDAT: .section .fartext.retained,"axR",@progbits
define i16 @retained() addrspace(1) {
  ret i16 4
}
$nodup = comdat nodeduplicate
; COMDAT: .section .fartext.nodup,"axG",@progbits,nodup{{$}}
define i16 @nodup() addrspace(1) comdat {
  ret i16 5
}
