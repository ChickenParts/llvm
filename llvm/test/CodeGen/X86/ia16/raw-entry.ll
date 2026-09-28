; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O0 -filetype=obj < %s -o %t.o
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 -stop-after=prolog-epilog < %s | FileCheck %s --check-prefix=MIR

target triple = "ia16-pc-msdos"

; The backend must stage the fourteen-word incoming snapshot before it changes
; any segment or the stack pointer. The byval object is copied into the new
; stack and the synthetic return slot is never consumed.
define void @raw_entry(ptr byval([14 x i16]) %incoming) #0 {
entry:
  %local = alloca [10 x i16], align 2
  %first = getelementptr [10 x i16], ptr %local, i16 0, i16 0
  %last = getelementptr [10 x i16], ptr %local, i16 0, i16 9
  store volatile i16 1, ptr %first, align 2
  store volatile i16 2, ptr %last, align 2
  br label %loop

loop:
  br label %loop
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
; CHECK: movw %cs, %ax
; CHECK: movw %ax, %es
; CHECK: movw %ss:-4(%bp), %ax
; CHECK: movw %ss:-6(%bp), %ax
; CHECK: movw %ss:-8(%bp), %ax
; CHECK: movw %ss:-10(%bp), %ax
; CHECK: movw %ss:-2(%bp), %ax
; CHECK: movw %ss:-12(%bp), %ax
; CHECK: movw %ss:(%bp), %ax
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
; CHECK: subw ${{[0-9]+}}, %sp
; CHECK-NOT: retw

; The raw entry transition is part of the prologue. Check the raw-specific
; original-SP capture, rather than the ordinary frame-pointer push.
; MIR-LABEL: name: raw_entry
; MIR: frame-setup {{.*}}LEA16r $bp, 1, $noreg, 2, $noreg
