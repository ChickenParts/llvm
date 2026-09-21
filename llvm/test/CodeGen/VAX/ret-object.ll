; REQUIRES: vax-registered-target
; RUN: llc -mtriple=vax-unknown-elf -filetype=obj %s -o %t.o
; RUN: llvm-objdump -s -j .text %t.o | FileCheck %s

; Entry mask, MOVL $42,R0, RET. The return-value operand is metadata,
; not another architectural operand after RET's single opcode byte.
; CHECK: 0000 0000d02a 5004{{[[:space:]]}}

define i32 @constant() {
  ret i32 42
}
