; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s --implicit-check-not=adc --implicit-check-not=sbb
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --implicit-check-not=adc --implicit-check-not=sbb
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=compact -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=DEFAULT --implicit-check-not=adc --implicit-check-not=sbb
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=large -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=DEFAULT --implicit-check-not=adc --implicit-check-not=sbb
;
; The 16-bit index type applies GEP offsets only to the offset word; the
; high word of the 32-bit packed pointer must not receive carry or borrow.
target datalayout = "e-m:e-p:16:16-p3:32:16:16:16-i16:16-i32:16-n8:16-S16"

define ptr addrspace(3) @advance(ptr addrspace(3) %p, i16 %n) {
; CHECK-LABEL: advance:
; CHECK: movw 6(%bp), %dx
; CHECK-NOT: adc
; CHECK-NOT: sbb
; CHECK: addw {{.*}}, %ax
; CHECK: ret
  %q = getelementptr i8, ptr addrspace(3) %p, i16 %n
  ret ptr addrspace(3) %q
}

define ptr addrspace(3) @positive(ptr addrspace(3) %p) {
; CHECK-LABEL: positive:
; CHECK: movw 6(%bp), %dx
; CHECK-NOT: adc
; CHECK-NOT: sbb
; CHECK: addw $32, %ax
; CHECK: ret
  %q = getelementptr i8, ptr addrspace(3) %p, i16 32
  ret ptr addrspace(3) %q
}

define ptr addrspace(3) @negative(ptr addrspace(3) %p) {
; CHECK-LABEL: negative:
; CHECK: movw 6(%bp), %dx
; CHECK-NOT: adc
; CHECK-NOT: sbb
; CHECK: addw $-2, %ax
; CHECK: ret
  %q = getelementptr i16, ptr addrspace(3) %p, i16 -1
  ret ptr addrspace(3) %q
}

define ptr addrspace(3) @scaled(ptr addrspace(3) %p, i32 %n) {
; CHECK-LABEL: scaled:
; CHECK: movw 6(%bp), %dx
; CHECK-NOT: adc
; CHECK-NOT: sbb
; CHECK: addw %{{[ac]x}}, %{{[ac]x}}
; CHECK: ret
  %q = getelementptr i16, ptr addrspace(3) %p, i32 %n
  ret ptr addrspace(3) %q
}

define ptr addrspace(3) @member(ptr addrspace(3) %p) {
; CHECK-LABEL: member:
; CHECK-NOT: adc
; CHECK-NOT: sbb
; CHECK: ret
  %q = getelementptr { i8, i16 }, ptr addrspace(3) %p, i16 0, i32 1
  ret ptr addrspace(3) %q
}

define <2 x ptr addrspace(3)> @vector(<2 x ptr addrspace(3)> %p,
                                    <2 x i16> %n) {
; CHECK-LABEL: vector:
; CHECK-NOT: adc
; CHECK-NOT: sbb
; CHECK: ret
  %q = getelementptr i8, <2 x ptr addrspace(3)> %p, <2 x i16> %n
  ret <2 x ptr addrspace(3)> %q
}

; AS0 is also a packed far pointer in compact and large models.
define ptr @default_advance(ptr %p, i16 %n) {
; DEFAULT-LABEL: default_advance:
; DEFAULT: movw {{[68]}}(%bp), %dx
; DEFAULT: addw {{.*}}, %ax
; DEFAULT: ret
  %q = getelementptr i8, ptr %p, i16 %n
  ret ptr %q
}
