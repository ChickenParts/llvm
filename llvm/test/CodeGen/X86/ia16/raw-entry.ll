; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 < %s | FileCheck %s

target triple = "ia16-pc-msdos"

; The backend must stage the fourteen-word incoming snapshot before it changes
; any segment or the stack pointer. The byval object is copied into the new
; stack and the synthetic return slot is never consumed.
define void @raw_entry(ptr byval([14 x i16]) %incoming) #0 {
  unreachable
}

attributes #0 = { "disable-tail-calls"="true"
                   "ia16-raw-entry"
                   "ia16-raw-entry-data-segment"="1"
                   "ia16-raw-entry-direction"="1"
                   "ia16-raw-entry-interrupt"="1"
                   "ia16-raw-entry-snapshot"="1"
                   "ia16-raw-entry-snapshot-scratch"="__entry_snapshot_scratch"
                   "ia16-raw-entry-stack-end"="__stack_end"
                   "ia16-raw-entry-stack-segment"="1" }

; CHECK-LABEL: raw_entry:
; CHECK: pushw %bp
; CHECK-NEXT: movw %sp, %bp
; CHECK: pushw %si
; CHECK: pushw %ax
; CHECK: pushw %bx
; CHECK: pushw %cx
; CHECK: pushw %dx
; CHECK: pushw %di
; CHECK: pushw %ds
; CHECK: pushw %es
; CHECK: pushw %ss
; CHECK: pushfw
; CHECK: movw $__entry_snapshot_scratch, %di
; CHECK: movw ${{.*}}__entry_snapshot_scratch{{.*}}, %ax
; CHECK: movw %ss:-4(%bp), %ax
; CHECK: movw %ss:-6(%bp), %ax
; CHECK: movw %ss:-8(%bp), %ax
; CHECK: movw %ss:-10(%bp), %ax
; CHECK: movw %ss:-2(%bp), %ax
; CHECK: movw %ss:-12(%bp), %ax
; CHECK: movw %ss:0(%bp), %ax
; CHECK: movw %ss:-14(%bp), %ax
; CHECK: movw %ss:-16(%bp), %ax
; CHECK: movw %ss:-18(%bp), %ax
; CHECK: leaw 2(%bp), %ax
; CHECK: movw %cs, %ax
; CHECK: movw %ss:-20(%bp), %ax
; CHECK: cli
; CHECK: movw %dx, %ss
; CHECK: movw %ax, %sp
; CHECK: cld
; CHECK: sti
; CHECK-NOT: retw
