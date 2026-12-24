; RUN: llc -mtriple=ia16-pc-msdos -target-abi=small -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefixes=FAR,HUGE
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=large -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefixes=FAR,HUGE

target datalayout = "e-m:e-p:16:16-p3:32:16:16:16-p4:32:16:16:16-i16:16-i32:16-n8:16-S16"

define i16 @far_member_access(ptr addrspace(3) %p) {
; FAR-LABEL: far_member_access:
; FAR:       movw {{.*}}, %es
; FAR:       movw %es:(%{{[a-z]+}}), %{{[a-z]+}}
; FAR-NOT:   movw {{.*}}, %es
; FAR:       movb %es:3(%{{[a-z]+}}), %{{[a-z]+}}
; FAR-NOT:   movw {{.*}}, %es
; FAR:       movb %es:5(%{{[a-z]+}}), %{{[a-z]+}}
; FAR-NOT:   movw {{.*}}, %es
; FAR:       movw %es:10(%{{[a-z]+}}), %{{[a-z]+}}
  %w0 = load volatile i16, ptr addrspace(3) %p, align 1
  %p3 = getelementptr i8, ptr addrspace(3) %p, i16 3
  %b3 = load volatile i8, ptr addrspace(3) %p3, align 1
  %p5 = getelementptr i8, ptr addrspace(3) %p, i16 5
  %b5 = load volatile i8, ptr addrspace(3) %p5, align 1
  %p10 = getelementptr i8, ptr addrspace(3) %p, i16 10
  %w10 = load volatile i16, ptr addrspace(3) %p10, align 1
  %e3 = zext i8 %b3 to i16
  %e5 = zext i8 %b5 to i16
  %s0 = add i16 %w0, %e3
  %s1 = add i16 %s0, %e5
  %s2 = add i16 %s1, %w10
  ret i16 %s2
}

define i32 @far_volatile_load(ptr addrspace(3) %p) {
; FAR-LABEL: far_volatile_load:
; FAR:       movw {{.*}}, %es
; FAR:       movw %es:(%{{[a-z]+}}), %{{[a-z]+}}
; FAR-NOT:   movw {{.*}}, %es
; FAR:       movw %es:2(%{{[a-z]+}}), %{{[a-z]+}}
  %v = load volatile i32, ptr addrspace(3) %p, align 1
  ret i32 %v
}

define void @far_volatile_store(ptr addrspace(3) %p, i32 %v) {
; FAR-LABEL: far_volatile_store:
; FAR:       movw {{.*}}, %es
; FAR:       movw %{{[a-z]+}}, %es:(%{{[a-z]+}})
; FAR-NOT:   movw {{.*}}, %es
; FAR:       movw %{{[a-z]+}}, %es:2(%{{[a-z]+}})
  store volatile i32 %v, ptr addrspace(3) %p, align 1
  ret void
}

define i32 @huge_volatile_load(ptr addrspace(4) %p) {
; HUGE-LABEL: huge_volatile_load:
; HUGE:       addw $2, [[OFF:%[a-z]+]]
; HUGE:       movb $1, %dl
; HUGE:       jb
; HUGE:       movb $0, %dl
; HUGE:       movb $4, %cl
; HUGE:       movw %{{[a-z]+}}, %di
; HUGE:       shrw %cl, %di
; HUGE:       movb $0, %dh
; HUGE:       movb $12, %cl
; HUGE:       shlw %cl, %dx
; HUGE:       orw %di, %dx
; HUGE:       addw %ax, %dx
; HUGE:       movw {{.*}}, %es
; HUGE:       movw %es:(%{{[a-z]+}}), %{{[a-z]+}}
; HUGE:       andw $15, [[OFF]]
; HUGE:       movw %dx, %es
; HUGE:       movw %es:(%{{[a-z]+}}), %{{[a-z]+}}
  %v = load volatile i32, ptr addrspace(4) %p, align 1
  ret i32 %v
}
