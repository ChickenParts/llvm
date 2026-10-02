; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68040 -mattr=+native-fpu,+fpu-emulation < %s | FileCheck %s --check-prefix=CHECK
; RUN: llc -verify-machineinstrs -mtriple=m68k-next-nextstep -mcpu=M68030 -mattr=+isa-68882,+native-fpu < %s | FileCheck %s --check-prefix=CHECK

; An inline-assembly result declared as float/double must be rounded to its
; declared C type before a following FPSR read. 040/060 have direct rounded
; register moves; a discrete 68881/68882 uses a typed memory round trip.
@seen_fpsr = global i32 0

define double @double_result_before_fpsr(double %x) {
entry:
  %result = call double asm "fetoxx $1,$0", "=f,f"(double %x) memory(none)
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret double %result
}

; The typed spill is already the exact binary64 value. A later source-level
; stack store and NeXT return marshalling must copy those bits without another
; FPU move that would clear the current FPSR exception byte.
define double @double_result_local_store_before_fpsr(double %x) {
entry:
  %slot = alloca double, align 8
  %result = call double asm "fetoxx $1,$0", "=f,f"(double %x) memory(none)
  store double %result, ptr %slot, align 8
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  %loaded = load double, ptr %slot, align 8
  ret double %loaded
}

define float @float_result_local_store_before_fpsr(float %x) {
entry:
  %slot = alloca float, align 4
  %result = call float asm "fsinx $1,$0", "=f,f"(float %x) memory(none)
  store float %result, ptr %slot, align 4
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  %loaded = load float, ptr %slot, align 4
  ret float %loaded
}

; Rewriting the frame store must leave the FPU value available to a later
; native instruction.
define double @double_result_with_fp_consumer(double %x) {
entry:
  %slot = alloca double, align 8
  %result = call double asm "fetoxx $1,$0", "=f,f"(double %x) memory(none)
  store double %result, ptr %slot, align 8
  %absolute = call double asm sideeffect "fabsx $1,$0", "=f,f,~{memory}"(double %result)
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret double %absolute
}

; A volatile store through an unknown pointer is not an eligible fixed-stack
; destination, so retain the original typed FPU store and memory semantics.
define void @volatile_output_store_fallback(double %x, ptr %destination) {
entry:
  %result = call double asm "fetoxx $1,$0", "=f,f"(double %x) memory(none)
  store volatile double %result, ptr %destination, align 8
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret void
}

define double @double_earlyclobber_output(double %x) {
entry:
  %result = call double asm "fetoxx $1,$0", "=&f,f"(double %x) memory(none)
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret double %result
}

define float @float_result_before_fpsr(float %x) {
entry:
  %result = call float asm "fsinx $1,$0", "=f,f"(float %x) memory(none)
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret float %result
}

define double @fpsr_write_then_read(double %x, i32 %new_status) {
entry:
  call void asm sideeffect "fmovel $0,fps", "d"(i32 %new_status) memory(none)
  %result = call double asm "fetoxx $1,$0", "=f,f"(double %x) memory(none)
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret double %result
}

define {double, double} @multiple_typed_outputs(double %x, double %y) {
entry:
  %pair = call {double, double} asm "fmove.x $2,$0\0A\09fmove.x $3,$1", "=f,=f,f,f"(double %x, double %y) memory(none)
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret {double, double} %pair
}

define double @tied_typed_output(double %x) {
entry:
  %result = call double asm sideeffect "fadd.x $1,$0", "=f,0,f"(double %x, double %x)
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret double %result
}

define {double, double} @two_tied_typed_outputs(double %x, double %y) {
entry:
  %pair = call {double, double} asm sideeffect "fadd.x $2,$0\0A\09fadd.x $3,$1", "=f,=f,0,1"(double %x, double %y)
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret {double, double} %pair
}

define void @discarded_value_but_fpsr_observed(double %x) {
entry:
  %unused = call double asm "fetoxx $1,$0", "=f,f"(double %x) memory(none)
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret void
}

define double @fpsr_read_in_successor(double %x) {
entry:
  %result = call double asm "fetoxx $1,$0", "=f,f"(double %x) memory(none)
  br label %read_status

read_status:
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret double %result
}

; An input-only `f` constraint can still execute an operation that changes
; FPSR, so it must remain ordered before a later status read.
define void @input_only_fpu_op_before_fpsr(double %x) {
entry:
  call void asm "fsqrt.x $0,%fp0", "f"(double %x) memory(none)
  %fpsr = call i32 asm "fmovel fps,$0", "=d"() memory(none)
  store i32 %fpsr, ptr @seen_fpsr
  ret void
}

; The original NeXT source uses `g` for FMOVE control-register transfers.
; The memory alternative needs an address register, and the register alternative
; must not select an immediate for an instruction with no immediate form.
define void @fpsr_read_general_memory(ptr %status) {
entry:
  call void asm sideeffect "fmovel fps,$0", "=*imr,~{memory}"(ptr elementtype(i32) %status)
  ret void
}

define void @fpsr_write_general_constant() {
entry:
  call void asm sideeffect "fmovel $0,fps", "imr,~{memory}"(i32 0)
  ret void
}

; A non-volatile, unused asm output remains removable.
define void @unused_nonvolatile_fpu_asm(double %x) {
entry:
  %unused = call double asm "fetoxx $1,$0", "=f,f"(double %x)
  ret void
}

; CHECK-LABEL: double_result_before_fpsr:
; CHECK: fetox.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK-NEXT: movem.l (0,%sp), %d[[HIGH:[0-7]]]
; CHECK-NEXT: movem.l %d[[HIGH]], (8,%sp)
; CHECK-NEXT: movem.l (4,%sp), %d[[LOW:[0-7]]]
; CHECK-NEXT: movem.l %d[[LOW]], (12,%sp)
; CHECK: fmove.l %fpsr,
; CHECK-NOT: fmove.d %fp{{[0-7]}}, (
; CHECK-LABEL: double_result_local_store_before_fpsr:
; CHECK: fetox.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK-NOT: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK-NOT: fmove.d %fp{{[0-7]}}, (
; CHECK-LABEL: float_result_local_store_before_fpsr:
; CHECK: fsin.x
; CHECK: fmove.s %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.s (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK-NEXT: movem.l (0,%sp), %d[[WORD:[0-7]]]
; CHECK-NEXT: movem.l %d[[WORD]], (4,%sp)
; CHECK: fmove.l %fpsr,
; CHECK-NOT: fmove.s %fp{{[0-7]}}, (
; CHECK-LABEL: double_result_with_fp_consumer:
; CHECK: fetox.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: movem.l (
; CHECK: movem.l %d{{[0-7]}}, (
; CHECK: fabs.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK-LABEL: volatile_output_store_fallback:
; CHECK: fetox.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK-SAME: %a
; CHECK: fmove.l %fpsr,
; CHECK-LABEL: double_earlyclobber_output:
; CHECK: fetox.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK-NOT: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK-NOT: fmove.d %fp{{[0-7]}}, (
; CHECK-LABEL: float_result_before_fpsr:
; CHECK: fsin.x
; CHECK: fmove.s %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.s (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fmove.l %fpsr,
; CHECK-LABEL: fpsr_write_then_read:
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fetox.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fmove.l %fpsr,
; CHECK-LABEL: multiple_typed_outputs:
; CHECK: fmove.x
; CHECK: fmove.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fmove.l %fpsr,
; CHECK-LABEL: tied_typed_output:
; CHECK: fadd.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fmove.l %fpsr,
; CHECK-LABEL: two_tied_typed_outputs:
; CHECK: fadd.x
; CHECK: fadd.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fmove.l %fpsr,
; CHECK-LABEL: discarded_value_but_fpsr_observed:
; CHECK: fetox.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fmove.l %fpsr,
; CHECK-LABEL: fpsr_read_in_successor:
; CHECK: fetox.x
; CHECK: fmove.d %fp{{[0-7]}}, (
; CHECK: fmove.l %fpsr,
; CHECK: fmove.d (
; CHECK: fmove.l {{.*}}, %fpsr
; CHECK: fmove.l %fpsr,
; CHECK-LABEL: input_only_fpu_op_before_fpsr:
; CHECK: fsqrt.x
; CHECK: fmove.l %fpsr,
; CHECK-LABEL: fpsr_read_general_memory:
; CHECK: fmove.l %fpsr,
; CHECK-SAME: %a
; CHECK-LABEL: fpsr_write_general_constant:
; CHECK-NOT: fmove.l #0, %fpsr
; CHECK: fmove.l %{{[ad]}}[[REG:[0-7]]], %fpsr
; CHECK-LABEL: unused_nonvolatile_fpu_asm:
; CHECK-NOT: fetox
