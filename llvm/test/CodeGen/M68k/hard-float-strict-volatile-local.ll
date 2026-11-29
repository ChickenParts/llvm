; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s
; RUN: llc -O2 -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR
; RUN: opt -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -passes='default<O2>' -S < %s | llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi | FileCheck %s
; RUN: not --crash llc -O2 -mtriple=m68k-linux-gnu -mcpu=M68020 -mattr=+hard-float-abi,+isa-68881 < %s 2>&1 | FileCheck %s --check-prefix=OLD
; OLD: M68k Linux hard-float ABI requires M68040 or later

declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @local_aligned(i32 %bits) strictfp {
; CHECK-LABEL: local_aligned:
; CHECK: {{(jsr|bra)}} __m68k_strict_fixsfsi_bits
; MIR-LABEL: name: local_aligned
; MIR: (volatile {{.*}}load (s32) from %ir.slot
  %slot = alloca float, align 4
  store i32 %bits, ptr %slot, align 4
  %v = load volatile float, ptr %slot, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @local_byte_aligned(i32 %bits) strictfp {
; CHECK-LABEL: local_byte_aligned:
; CHECK: {{(jsr|bra)}} __m68k_strict_fixsfsi_bits
; MIR-LABEL: name: local_byte_aligned
; MIR: (volatile {{.*}}load (s32) from %ir.slot
  %slot = alloca float, align 1
  store i32 %bits, ptr %slot, align 1
  %v = load volatile float, ptr %slot, align 1
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @local_atomic(i32 %bits) strictfp {
; CHECK-LABEL: local_atomic:
; CHECK: {{(jsr|bra)}} __m68k_strict_fixsfsi_bits
; MIR-LABEL: name: local_atomic
; MIR: load monotonic (s32) from %ir.slot)
  %slot = alloca float, align 4
  store i32 %bits, ptr %slot, align 4
  %v = load atomic float, ptr %slot monotonic, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @local_odd(i32 %bits) strictfp {
; CHECK-LABEL: local_odd:
; CHECK: {{(jsr|bra)}} __m68k_strict_fixsfsi_bits
; MIR-LABEL: name: local_odd
; MIR: (volatile {{.*}}load (s32) from %ir.p, align 1)
  %buf = alloca [8 x i8], align 2
  %p = getelementptr i8, ptr %buf, i32 1
  store i32 %bits, ptr %p, align 1
  %v = load volatile float, ptr %p, align 1
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  ret i32 %r
}
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
define i32 @local_double(i64 %bits) strictfp {
; CHECK-LABEL: local_double:
; CHECK: {{(jsr|bra)}} __m68k_strict_fixdfsi_bits
; MIR-LABEL: name: local_double
; MIR: (volatile {{.*}}load (s64) from %ir.slot, align 1)
  %slot = alloca double, align 1
  store i64 %bits, ptr %slot, align 1
  %v = load volatile double, ptr %slot, align 1
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %v, metadata !"fpexcept.strict")
  ret i32 %r
}
define i32 @local_integer_stores(i32 %a, i32 %b, i1 %pick) strictfp {
; CHECK-LABEL: local_integer_stores:
; CHECK-NOT: fmove.
; CHECK: {{(jsr|bra)}} __m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %slot = alloca float, align 4
  store i32 %a, ptr %slot, align 4
  br i1 %pick, label %overwrite, label %finish
overwrite:
  store i32 %b, ptr %slot, align 4
  br label %finish
finish:
  %v = load float, ptr %slot, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %v, metadata !"fpexcept.strict")
  ret i32 %r
}
