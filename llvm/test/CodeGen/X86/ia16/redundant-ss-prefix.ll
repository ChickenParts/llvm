; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs \
; RUN:   -show-mc-encoding < %s | FileCheck %s --check-prefix=IA16

; An SS override costs one byte when the final 8086 address uses BP, whose
; default segment is already SS. Other address defaults and explicit prefixes
; must retain their existing meaning.

target triple = "ia16-none-elf"

define i16 @ss_bp(ptr addrspace(2) %p) {
; IA16-LABEL: ss_bp:
; IA16: movw (%bp), %ax {{.*}}encoding: [0x8b,0x46,0x00]
  %bp = call ptr addrspace(2) asm sideeffect "", "={bp},0"(ptr addrspace(2) %p)
  %v = load volatile i16, ptr addrspace(2) %bp
  ret i16 %v
}

define void @ss_bp_store(ptr addrspace(2) %p, i16 %v) {
; IA16-LABEL: ss_bp_store:
; IA16: movw %ax, (%bp) {{.*}}encoding: [0x89,0x46,0x00]
  %bp = call ptr addrspace(2) asm sideeffect "", "={bp},0"(ptr addrspace(2) %p)
  store volatile i16 %v, ptr addrspace(2) %bp
  ret void
}

define i1 @ss_bp_cmp(ptr addrspace(2) %p) {
; IA16-LABEL: ss_bp_cmp:
; IA16: cmpw $4660, (%bp) {{.*}}encoding: [0x81,0x7e,0x00,0x34,0x12]
  %bp = call ptr addrspace(2) asm sideeffect "", "={bp},0"(ptr addrspace(2) %p)
  %v = load i16, ptr addrspace(2) %bp
  %equal = icmp eq i16 %v, 4660
  ret i1 %equal
}

define i16 @ss_bp_add(ptr addrspace(2) %p, i16 %a) {
; IA16-LABEL: ss_bp_add:
; IA16: addw (%bp), %ax {{.*}}encoding: [0x03,0x46,0x00]
  %bp = call ptr addrspace(2) asm sideeffect "", "={bp},0"(ptr addrspace(2) %p)
  %v = load i16, ptr addrspace(2) %bp
  %r = add i16 %a, %v
  ret i16 %r
}

define i16 @ss_si(ptr addrspace(2) %p) {
; IA16-LABEL: ss_si:
; IA16: movw %ss:(%si), %ax {{.*}}encoding: [0x36,0x8b,0x04]
  %si = call ptr addrspace(2) asm sideeffect "", "={si},0"(ptr addrspace(2) %p)
  %v = load volatile i16, ptr addrspace(2) %si
  ret i16 %v
}

define i16 @ds_si(ptr %p) {
; IA16-LABEL: ds_si:
; IA16: movw (%si), %ax
; IA16-NOT: %ss:
  %si = call ptr asm sideeffect "", "={si},0"(ptr %p)
  %v = load volatile i16, ptr %si
  ret i16 %v
}

define i16 @far_es(ptr addrspace(3) %p) {
; IA16-LABEL: far_es:
; IA16: movw %es:
  %v = load volatile i16, ptr addrspace(3) %p
  ret i16 %v
}

define void @explicit_ss_asm() {
; IA16-LABEL: explicit_ss_asm:
; IA16: movw %ss:(%bp), %ax {{.*}}encoding: [0x36,0x8b,0x46,0x00]
  call void asm sideeffect "movw %ss:(%bp), %ax", "~{ax},~{bp}"()
  ret void
}
