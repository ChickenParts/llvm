; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.obj
; RUN: llc -mtriple=ia16-pc-none-elf -mcpu=8086 -verify-machineinstrs %s -o - | FileCheck %s
; Extracting AH into a word must not introduce MOVZX32rr8/GR32 on IA-16.
; This is the function selector in ChickenDOS xms_api_bridge_dispatch.
define x86_watcallcc i16 @high_byte(i16 %word) {
; CHECK-LABEL: high_byte:
; CHECK-NOT: movzb
; CHECK-NOT: %eax
; CHECK: retw
  %byte = lshr i16 %word, 8
  ret i16 %byte
}
