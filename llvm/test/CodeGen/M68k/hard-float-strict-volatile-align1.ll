; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68060 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68060 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=MIR

declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)


define i32 @copy64(ptr %in, ptr %out) strictfp {
; ASM-LABEL: copy64:
; ASM: movem.l {{.*}}, %d
; ASM: movem.l %d{{.*}}, {{.*}}
; ASM: jsr __m68k_strict_fixdfsi_bits
; MIR-LABEL: name: copy64
; MIR: MOVEM64_LOAD_P {{.*}}volatile load (s64) from %ir.in, align 1
; MIR: MOVEM64_STORE_P {{.*}}volatile store (s64) into %ir.out, align 1
  %v = load volatile double, ptr %in, align 1
  store volatile double %v, ptr %out, align 1
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %v, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @copy64_bits(ptr %in, ptr %out) {
; ASM-LABEL: copy64_bits:
; ASM-NOT: fmove
; ASM: movem.l {{.*}}, %d
; ASM-NOT: fmove
; ASM: movem.l %d{{.*}}, {{.*}}
; ASM-NOT: fmove
; MIR-LABEL: name: copy64_bits
; MIR: MOVEM64_LOAD_P {{.*}}volatile load (s64) from %ir.in, align 1
; MIR: MOVEM64_STORE_P {{.*}}volatile store (s64) into %ir.out, align 1
  %v = load volatile double, ptr %in, align 1
  store volatile double %v, ptr %out, align 1
  %bits = bitcast double %v to i64
  %lo = trunc i64 %bits to i32
  ret i32 %lo
}
