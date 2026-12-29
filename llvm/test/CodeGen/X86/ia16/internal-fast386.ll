; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O2 -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MASK

target triple = "ia16-pc-msdos"

; A static FastCC edge is private only when both caller and callee carry the
; 386 floor. The ordinary external API keeps the established IA-16 ABI.
define internal fastcc i32 @private386(i32 %a, i32 %b, i64 %wide) #1 {
entry:
  %lo = trunc i64 %wide to i32
  %ab = add i32 %a, %b
  %sum = add i32 %ab, %lo
  ret i32 %sum
}

define i32 @public386(i32 %a, i32 %b, i64 %wide) #1 {
entry:
  %sum = call fastcc i32 @private386(i32 %a, i32 %b, i64 %wide)
  %result = add i32 %sum, 9
  ret i32 %result
}

define internal fastcc i64 @private_i64(i64 %a, i64 %b) #1 {
entry:
  %sum = add i64 %a, %b
  ret i64 %sum
}

define i64 @public_i64(i64 %a, i64 %b) #1 {
entry:
  %sum = call fastcc i64 @private_i64(i64 %a, i64 %b)
  ret i64 %sum
}

define internal fastcc ptr addrspace(3) @private_far_identity(
    ptr addrspace(3) %p) #1 {
entry:
  ret ptr addrspace(3) %p
}

define internal fastcc ptr addrspace(3) @private_far_forward(
    ptr addrspace(3) %p) #1 {
entry:
  %result = call fastcc ptr addrspace(3) @private_far_identity(
      ptr addrspace(3) %p)
  ret ptr addrspace(3) %result
}

define ptr addrspace(3) @public_far_forward(ptr addrspace(3) %p) #1 {
entry:
  %result = call fastcc ptr addrspace(3) @private_far_forward(
      ptr addrspace(3) %p)
  ret ptr addrspace(3) %result
}

; A helper called from both CPU floors keeps the old pair ABI everywhere. A
; 386-only caller must not silently change the 8086 caller's call contract.
define internal fastcc i32 @mixed_floor(i32 %a, i32 %b) #1 {
  %sum = add i32 %a, %b
  ret i32 %sum
}

define i32 @caller386_to_mixed(i32 %a, i32 %b) #1 {
  %sum = call fastcc i32 @mixed_floor(i32 %a, i32 %b)
  ret i32 %sum
}

define i32 @caller8086_to_mixed(i32 %a, i32 %b) #2 {
  %sum = call fastcc i32 @mixed_floor(i32 %a, i32 %b)
  ret i32 %sum
}

attributes #1 = { noinline "target-cpu"="i386" "target-features"="+16bit-mode,+isa-386,+x87,-32bit-mode,-64bit-mode" }
attributes #2 = { noinline "target-features"="+16bit-mode,-isa-386,-x87,-32bit-mode,-64bit-mode" }

; The promoted callee and call use dword register/stack values, so no 16-bit
; pair reassembly is needed at the private boundary.
; CHECK-LABEL: private386:
; CHECK: addl
; CHECK-NOT: shll $16
; CHECK-NOT: orl
; CHECK: retw
; CHECK-LABEL: public386:
; CHECK: callw private386
; CHECK-NOT: shll $16
; CHECK-NOT: orl
; The native argument/result registers must not imply i386 callee saves.
; MASK: CALLpcrel16 @private386, CustomRegMask($bh,$bl,$bp,$bph,$bpl,$bx,$di,$dih,$dil,$si,$sih,$sil)
; CHECK-LABEL: private_i64:
; CHECK: addl
; CHECK: adcl
; CHECK: retw $8
; CHECK-LABEL: public_i64:
; CHECK: callw private_i64
; CHECK: movl %edx, %ecx
; CHECK: movl %eax, %edx
; CHECK: shrl $16, %edx
; CHECK: movl %ecx, %ebx
; CHECK: shrl $16, %ebx
; A far pointer is one native dword on an internal 386-only edge. The
; forwarder must not rebuild the external word-pair representation.
; CHECK-LABEL: private_far_identity:
; CHECK: retw
; CHECK-LABEL: private_far_forward:
; CHECK: callw private_far_identity
; CHECK-NOT: shll $16
; CHECK-NOT: orl
; The public far-pointer wrapper still accepts and returns the IA-16 pair ABI.
; CHECK-LABEL: public_far_forward:
; CHECK: callw private_far_forward
; CHECK: movl %eax, %edx
; CHECK: shrl $16, %edx

; The mixed-floor helper and both call sites retain ordinary IA-16 pairs.
; CHECK-LABEL: mixed_floor:
; CHECK: shll $16
; CHECK: orl
; CHECK: retw
; CHECK-LABEL: caller386_to_mixed:
; CHECK: callw mixed_floor
; CHECK-LABEL: caller8086_to_mixed:
; CHECK: callw mixed_floor
