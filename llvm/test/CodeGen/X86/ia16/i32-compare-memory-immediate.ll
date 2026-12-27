; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=386
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=8086 --implicit-check-not=cmpl
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -O2 -stop-after=peephole-opt < %s | FileCheck %s --check-prefix=MIR

; A word-pair load at offset 0xfffe wraps the high word back to offset zero.
; An aligned dword access is safe: the largest aligned 16-bit offset is 0xfffc.
define i16 @aligned_ult(ptr addrspace(2) %p) {
; 386-LABEL: aligned_ult:
; 386: cmpl $20, %ss:
; 386-NOT: cmpw $20
; 386-NOT: sbbw $0
; 8086-LABEL: aligned_ult:
; 8086: cmpw $20
; 8086: sbbw $0
  %v = load i32, ptr addrspace(2) %p, align 4
  %c = icmp ult i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

define i16 @aligned_uge(ptr addrspace(2) %p) {
; 386-LABEL: aligned_uge:
; 386: cmpl $20, %ss:
; 386: setae
  %v = load i32, ptr addrspace(2) %p, align 4
  %c = icmp uge i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

; Unsigned <= is canonicalized to unsigned < 21, so its CF-only result folds.
define i16 @aligned_ule(ptr addrspace(2) %p) {
; 386-LABEL: aligned_ule:
; 386: cmpl $21, %ss:
; 386-NOT: sbbw $0
  %v = load i32, ptr addrspace(2) %p, align 4
  %c = icmp ule i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

; Near data uses DS and keeps a 16-bit effective address.
define i16 @ds_aligned_ult(ptr %p) {
; 386-LABEL: ds_aligned_ult:
; 386: cmpl $20, (%bx)
  %v = load i32, ptr %p, align 4
  %c = icmp ult i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

; Far data/code pointers are segment:offset pairs, not one SS offset.
define i16 @far_data_aligned_ult(ptr addrspace(3) %p) {
; 386-LABEL: far_data_aligned_ult:
; 386: movl %es:(%bx), %eax
; 386: cmpl $20, %e
  %v = load i32, ptr addrspace(3) %p, align 4
  %c = icmp ult i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

define i16 @far_code_aligned_ult(ptr addrspace(6) %p) {
; 386-LABEL: far_code_aligned_ult:
; 386: movl %es:(%bx), %eax
; 386: cmpl $20, %e
  %v = load i32, ptr addrspace(6) %p, align 4
  %c = icmp ult i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

; A module can mix a 386 function with a legacy 8086 function.
define i16 @mixed_8086_aligned_ult(ptr addrspace(2) %p) #0 {
; 386-LABEL: mixed_8086_aligned_ult:
; 386-NOT: cmpl $20
; 386: cmpw $20
; 386: sbbw $0
  %v = load i32, ptr addrspace(2) %p, align 4
  %c = icmp ult i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

; An align-2 address can be 0xfffe, where the two word accesses are not a
; contiguous dword read in the SS segment.
define i16 @unaligned_ult(ptr addrspace(2) %p) {
; 386-LABEL: unaligned_ult:
; 386: movzwl %ss:(%bx),
; 386: movzwl %ss:2(%bx),
; 386: cmpl $20, %e
  %v = load i32, ptr addrspace(2) %p, align 2
  %c = icmp ult i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

; Keep the existing word-sized volatile accesses through an explicit SS offset.
define i16 @volatile_ult(ptr addrspace(2) %p) {
; 386-LABEL: volatile_ult:
; 386: movzwl %ss:(%bx),
; 386: movzwl %ss:2(%bx),
; 386: cmpl $20, %e
  %v = load volatile i32, ptr addrspace(2) %p, align 4
  %c = icmp ult i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

define i16 @multiuse_ult(ptr addrspace(2) %p) {
; 386-LABEL: multiuse_ult:
; 386: movl %ss:(%bx), %eax
; 386: cmpl $20, %eax
  %v = load i32, ptr addrspace(2) %p, align 4
  %c = icmp ult i32 %v, 20
  %lo = trunc i32 %v to i16
  %r = zext i1 %c to i16
  %sum = add i16 %r, %lo
  ret i16 %sum
}

; Compare all 32 bits for equality.
define i16 @aligned_eq(ptr addrspace(2) %p) {
; 386-LABEL: aligned_eq:
; 386: cmpl $20, %ss:
  %v = load i32, ptr addrspace(2) %p, align 4
  %c = icmp eq i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

; A dword comparison also accepts immediates outside the signed byte range.
define i16 @aligned_large_imm(ptr addrspace(2) %p) {
; 386-LABEL: aligned_large_imm:
; 386: cmpl $300, %ss:
  %v = load i32, ptr addrspace(2) %p, align 4
  %c = icmp ult i32 %v, 300
  %r = zext i1 %c to i16
  ret i16 %r
}

; Keep a separately annotated load when the compare would drop its metadata.
define i16 @aligned_metadata_ult(ptr addrspace(2) %p) {
; MIR-LABEL: name: aligned_metadata_ult
; MIR: MOV32rm {{.*}}, pcsections !{{[0-9]+}}, mmra !{{[0-9]+}} :: (load (s32) from %ir.p, addrspace 2)
  %v = load i32, ptr addrspace(2) %p, align 4, !pcsections !0, !mmra !1
  %c = icmp ult i32 %v, 20
  %r = zext i1 %c to i16
  ret i16 %r
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
!0 = !{!"section_no_aux"}
!1 = !{!"amdgpu-synchronize-as", !"global"}
