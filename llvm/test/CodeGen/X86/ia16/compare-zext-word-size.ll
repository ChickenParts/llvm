; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I386

; Carry from the high-word SBB is the full unsigned comparison result.
define i16 @ult32(i32 %a, i32 %b) #0 {
; CHECK-LABEL: ult32:
; CHECK: cmpw
; CHECK-NEXT: sbbw
; CHECK-NEXT: sbbw %ax, %ax
; CHECK-NEXT: negw %ax
; CHECK-NOT: jb
; CHECK: retw
; I386-LABEL: ult32:
; I386: setb
  %c = icmp ult i32 %a, %b
  %r = zext i1 %c to i16
  ret i16 %r
}

define i16 @uge32(i32 %a, i32 %b) #0 {
; CHECK-LABEL: uge32:
; CHECK: cmpw
; CHECK-NEXT: sbbw
; CHECK-NEXT: sbbw %ax, %ax
; CHECK-NEXT: incw %ax
; CHECK-NOT: jae
; CHECK: retw
  %c = icmp uge i32 %a, %b
  %r = zext i1 %c to i16
  ret i16 %r
}

define i16 @ugt32(i32 %a, i32 %b) #0 {
; CHECK-LABEL: ugt32:
; CHECK: cmpw
; CHECK-NEXT: sbbw
; CHECK-NEXT: sbbw %ax, %ax
; CHECK-NEXT: negw %ax
; CHECK: retw
  %c = icmp ugt i32 %a, %b
  %r = zext i1 %c to i16
  ret i16 %r
}

define i16 @ule32(i32 %a, i32 %b) #0 {
; CHECK-LABEL: ule32:
; CHECK: cmpw
; CHECK-NEXT: sbbw
; CHECK-NEXT: sbbw %ax, %ax
; CHECK-NEXT: incw %ax
; CHECK: retw
  %c = icmp ule i32 %a, %b
  %r = zext i1 %c to i16
  ret i16 %r
}

define i16 @ne16(i16 %a, i16 %b) #0 {
; CHECK-LABEL: ne16:
; CHECK: subw
; CHECK-NEXT: negw
; CHECK-NEXT: sbbw %ax, %ax
; CHECK-NEXT: negw %ax
; CHECK-NOT: jne
; CHECK: retw
; I386-LABEL: ne16:
; I386: setne
  %c = icmp ne i16 %a, %b
  %r = zext i1 %c to i16
  ret i16 %r
}

define i16 @eq16(i16 %a, i16 %b) #0 {
; CHECK-LABEL: eq16:
; CHECK: subw
; CHECK-NEXT: negw
; CHECK-NEXT: sbbw %ax, %ax
; CHECK-NEXT: incw %ax
; CHECK-NOT: je
; CHECK: retw
  %c = icmp eq i16 %a, %b
  %r = zext i1 %c to i16
  ret i16 %r
}

; A separate flags user and live comparison operands remain valid.
define i32 @live_flags(i32 %a, i32 %b, ptr %out) #0 {
  %c = icmp ult i32 %a, %b
  %r = zext i1 %c to i16
  store volatile i16 %r, ptr %out, align 2
  br i1 %c, label %less, label %other
less:
  ret i32 %a
other:
  ret i32 %b
}

attributes #0 = { minsize optsize }
