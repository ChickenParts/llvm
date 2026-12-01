; RUN: llc -mtriple=i386-unknown-none-elf -filetype=obj -o %t %s
; RUN: llvm-objdump -d %t | FileCheck %s
; RUN: llc -mtriple=i386-unknown-none-elf -o %t.s %s
; RUN: llvm-mc -triple=i386-unknown-none-elf -filetype=obj %t.s -o %t.roundtrip
; RUN: llvm-objdump -d %t.roundtrip | FileCheck %s
; CHECK-LABEL: <vector_table>:
; CHECK: 0: 6a 00{{.*}}pushl $0x0
; CHECK-NEXT: 2: e9 f9 06 00 00{{.*}}jmp 0x700
; CHECK: 379: 6a 7f{{.*}}pushl $0x7f
; CHECK: 380: 6a 80{{.*}}pushl $-0x80
; CHECK: 6f9: 6a ff{{.*}}pushl $-0x1
; CHECK-NEXT: 6fb: e9 00 00 00 00{{.*}}jmp 0x700
; CHECK-NEXT: 700: 60{{.*}}pushal
; CHECK: andl $0xff
; CHECK: calll
; CHECK: popal
; CHECK: addl $0x4, %esp
; CHECK: iretl
 define void @vector_table(ptr %state, i32 %vector) nounwind #0 { ret void }
attributes #0 = { "x86-owned-interrupt32-stack-top"="stack_top" "x86-owned-interrupt32-data-selector"="32" "x86-owned-interrupt32-stack-selector"="40" "x86-owned-interrupt32-vector-table" }
