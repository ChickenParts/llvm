; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.8086.obj
; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=80186 -verify-machineinstrs -filetype=obj %s -o %t.186.obj
; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=80286 -verify-machineinstrs -filetype=obj %s -o %t.286.obj
; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=80386 -verify-machineinstrs -filetype=obj %s -o %t.386.obj
; RUN: llc -mtriple=ia16-pc-none-elf -mcpu=8086 %s -o - | FileCheck %s
; The low word of a product does not require 386 two-operand IMUL. Older
; CPUs use the implicit DX:AX result and discard its high word.
define x86_watcallcc i16 @low_product(i16 %a, i16 %b) {
; CHECK-LABEL: low_product:
; CHECK: imulw{{[ \t]+[^,]+$}}
; CHECK: retw
  %product = mul i16 %a, %b
  ret i16 %product
}
; ChickenDOS find_handle_entry scales its index by 12 while optimizing for size.
define x86_watcallcc i16 @entry_stride(i16 %index) minsize optsize {
; CHECK-LABEL: entry_stride:
; CHECK-NOT: imulw{{.*}},
; CHECK: retw
  %offset = mul i16 %index, 12
  ret i16 %offset
}
