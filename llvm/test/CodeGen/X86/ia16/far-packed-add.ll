; RUN: llc -mtriple=ia16-pc-msdos -target-abi=small -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=FAR
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=compact -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefixes=FAR,DEFAULT
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=large -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefixes=FAR,DEFAULT

target datalayout = "e-m:e-p:16:16-p3:32:16:16:16-i16:16-i32:16-n8:16-S16"

; Typed far-pointer arithmetic wraps the offset word and keeps the segment.
define i8 @far_gep_load(ptr addrspace(3) %p) {
; FAR-LABEL: far_gep_load:
; FAR-NOT:   adc
; FAR:       lesw {{.*}}, %{{[a-z]+}}
; FAR:       movb %es:4(%{{[a-z]+}}), %{{[a-z]+}}
; FAR-NOT:   adc
  %q = getelementptr i8, ptr addrspace(3) %p, i16 4
  %v = load volatile i8, ptr addrspace(3) %q, align 1
  ret i8 %v
}

define void @far_gep_store(ptr addrspace(3) %p, i8 %v) {
; FAR-LABEL: far_gep_store:
; FAR-NOT:   adc
; FAR:       lesw {{.*}}, %{{[a-z]+}}
; FAR:       movb %{{[a-z]+}}, %es:4(%{{[a-z]+}})
; FAR-NOT:   adc
  %q = getelementptr i8, ptr addrspace(3) %p, i16 4
  store volatile i8 %v, ptr addrspace(3) %q, align 1
  ret void
}

; Integer arithmetic on the packed seg:off value is a full 32-bit add. A
; carry out of the offset word must advance the segment selector.
define i8 @far_packed_add_load(i32 %packed) {
; FAR-LABEL: far_packed_add_load:
; FAR:       addw $4,
; FAR-NEXT:  adcw $0,
  %sum = add i32 %packed, 4
  %q = inttoptr i32 %sum to ptr addrspace(3)
  %v = load volatile i8, ptr addrspace(3) %q, align 1
  ret i8 %v
}

define void @far_packed_add_store(i32 %packed, i8 %v) {
; FAR-LABEL: far_packed_add_store:
; FAR:       addw $4,
; FAR-NEXT:  adcw $0,
  %sum = add i32 %packed, 4
  %q = inttoptr i32 %sum to ptr addrspace(3)
  store volatile i8 %v, ptr addrspace(3) %q, align 1
  ret void
}

; Narrowing this nonvolatile word load to its high byte creates an internal
; one-byte memory displacement. That displacement wraps the offset without
; adding a second carry to the packed selector.
define i8 @far_packed_add_narrow_high_load(i32 %packed) {
; FAR-LABEL: far_packed_add_narrow_high_load:
; FAR:       addw $4,
; FAR:       adcw $0,
; FAR-NOT:   adcw
; FAR:       movw {{.*}}, %es
; FAR-NOT:   adcw
; FAR:       movb %es:1(%{{[a-z]+}}), %{{[a-z]+}}
  %sum = add i32 %packed, 4
  %q = inttoptr i32 %sum to ptr addrspace(3)
  %word = load i16, ptr addrspace(3) %q, align 1
  %high = lshr i16 %word, 8
  %byte = trunc i16 %high to i8
  ret i8 %byte
}

; AS0 is also a packed far pointer in compact and large memory models.
define i8 @default_gep_load(ptr %p) {
; DEFAULT-LABEL: default_gep_load:
; DEFAULT-NOT:   adc
; DEFAULT:       lesw {{.*}}, %{{[a-z]+}}
; DEFAULT:       movb %es:4(%{{[a-z]+}}), %{{[a-z]+}}
; DEFAULT-NOT:   adc
  %q = getelementptr i8, ptr %p, i16 4
  %v = load volatile i8, ptr %q, align 1
  ret i8 %v
}

define void @default_gep_store(ptr %p, i8 %v) {
; DEFAULT-LABEL: default_gep_store:
; DEFAULT-NOT:   adc
; DEFAULT:       lesw {{.*}}, %{{[a-z]+}}
; DEFAULT:       movb %{{[a-z]+}}, %es:4(%{{[a-z]+}})
; DEFAULT-NOT:   adc
  %q = getelementptr i8, ptr %p, i16 4
  store volatile i8 %v, ptr %q, align 1
  ret void
}

define i8 @default_packed_add_load(i32 %packed) {
; DEFAULT-LABEL: default_packed_add_load:
; DEFAULT:       addw $4,
; DEFAULT-NEXT:  adcw $0,
  %sum = add i32 %packed, 4
  %q = inttoptr i32 %sum to ptr
  %v = load volatile i8, ptr %q, align 1
  ret i8 %v
}

define void @default_packed_add_store(i32 %packed, i8 %v) {
; DEFAULT-LABEL: default_packed_add_store:
; DEFAULT:       addw $4,
; DEFAULT-NEXT:  adcw $0,
  %sum = add i32 %packed, 4
  %q = inttoptr i32 %sum to ptr
  store volatile i8 %v, ptr %q, align 1
  ret void
}

define i8 @default_packed_add_narrow_high_load(i32 %packed) {
; DEFAULT-LABEL: default_packed_add_narrow_high_load:
; DEFAULT:       addw $4,
; DEFAULT:       adcw $0,
; DEFAULT-NOT:   adcw
; DEFAULT:       movw {{.*}}, %es
; DEFAULT-NOT:   adcw
; DEFAULT:       movb %es:1(%{{[a-z]+}}), %{{[a-z]+}}
  %sum = add i32 %packed, 4
  %q = inttoptr i32 %sum to ptr
  %word = load i16, ptr %q, align 1
  %high = lshr i16 %word, 8
  %byte = trunc i16 %high to i8
  ret i8 %byte
}
