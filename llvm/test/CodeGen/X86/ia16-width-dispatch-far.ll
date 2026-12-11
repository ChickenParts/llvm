; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -filetype=obj %s -o %t.o
; RUN: llvm-objdump -dr --mattr=+16bit-mode %t.o | FileCheck %s

define void @dispatch() naked nounwind "ia16-dispatched-far-entry" "ia16-dispatched-far-control"="control" "ia16-dispatched-far-stack-top"="stack_top" "ia16-dispatched-far-stack-stride"="512" "ia16-dispatched-far-legacy"="legacy" "ia16-dispatched-far-wide"="wide" {
  unreachable
}

define void @dispatch_overflow() naked nounwind "ia16-dispatched-far-entry" "ia16-dispatched-far-control"="control" "ia16-dispatched-far-stack-top"="stack_top" "ia16-dispatched-far-stack-stride"="512" "ia16-dispatched-far-legacy"="legacy" "ia16-dispatched-far-wide"="wide" "ia16-dispatched-far-overflow-code"="128" {
  unreachable
}

; CHECK-LABEL: <dispatch>:
; CHECK-NEXT: eb 03
; CHECK-NEXT: 90
; CHECK-NEXT: 90
; CHECK-NEXT: 90
; CHECK-NEXT: {{.*}}pushfw
; CHECK-NEXT: {{.*}}cli
; CHECK: R_386_16 control
; CHECK: {{.*}}stc
; CHECK-NEXT: {{.*}}lretw
; CHECK-NOT: pushl
; CHECK: {{.*}}rep{{.*}}movsw
; CHECK: R_386_PC16 legacy
; CHECK: {{.*}}popfw
; CHECK-NEXT: {{.*}}lretw
; CHECK: {{.*}}pushl %esp
; CHECK: {{.*}}rep{{.*}}movsw
; CHECK: R_386_PC16 wide
; CHECK: {{.*}}popl %eax
; CHECK: {{.*}}addw $0x4, %sp
; CHECK-NEXT: {{.*}}popfw
; CHECK-NEXT: {{.*}}lretw

; CHECK-LABEL: <dispatch_overflow>:
; CHECK-NEXT: eb 03
; CHECK-NEXT: 90
; CHECK-NEXT: 90
; CHECK-NEXT: 90
; CHECK: b8 00 00{{.*}}movw
; CHECK-NEXT: b3 80{{.*}}movb
; CHECK-NEXT: {{.*}}popfw
; CHECK-NEXT: {{.*}}stc
; CHECK-NEXT: {{.*}}lretw
