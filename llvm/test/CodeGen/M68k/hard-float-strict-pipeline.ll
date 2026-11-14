; RUN: clang -target m68k-linux-gnu -mcpu=M68040 -mhard-float -O2 -S -emit-llvm -x ir %s -o - | FileCheck %s
; RUN: clang -target m68k-linux-gnu -mcpu=M68040 -mhard-float -O2 -flto -S -emit-llvm -x ir %s -o - | FileCheck %s
; RUN: clang -target m68k-linux-gnu -mcpu=M68040 -mhard-float -O2 -S -x ir %s -o - | FileCheck %s --check-prefix=ASM
; RUN: llvm-as %s -o %t.bc
; RUN: ld.lld -m m68kchickenos -r --lto-O2 --save-temps %t.bc -o %t.o
; RUN: llvm-dis %t.o.0.4.opt.bc -o - | FileCheck %s
; RUN: opt -thinlto-bc -unified-lto %s -o %t.thin.bc
; RUN: ld.lld -m m68kchickenos -r --lto=thin --lto-O2 --save-temps %t.thin.bc -o %t.thin.o
; RUN: llvm-dis %t.thin.bc.4.opt.bc -o - | FileCheck %s

target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16"
target triple = "m68k-unknown-linux-gnu"
declare float @llvm.experimental.constrained.fadd.f32(float, float, metadata, metadata)
declare void @observer()
define float @ordered(float %a, float %b) strictfp #0 {
; CHECK-LABEL: define{{.*}} @ordered
; CHECK: call{{.*}} @__m68k_strict_addsf_bits
; CHECK: call{{.*}} @observer
  %r = call float @llvm.experimental.constrained.fadd.f32(float %a, float %b, metadata !"round.dynamic", metadata !"fpexcept.strict")
  call void @observer()
  ret float %r
}

attributes #0 = { "target-cpu"="M68040" "target-features"="+hard-float-abi" }

declare i32 @llvm.experimental.constrained.fptosi.i32.f32(float, metadata)
define i32 @atomic_input(ptr %p, ptr %out) strictfp #0 {
; CHECK-LABEL: define{{.*}} @atomic_input
; CHECK: load atomic i32
; CHECK: store atomic i32
; CHECK: call{{.*}} @__m68k_strict_fixsfsi_bits
  %x = load atomic float, ptr %p seq_cst, align 4
  store atomic float %x, ptr %out seq_cst, align 4
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @selected(i1 %cond, float %a, float %b) strictfp #0 {
; ASM-LABEL: selected:
; ASM-NOT: fmove
; ASM: jsr {{.*}}__m68k_strict_fixsfsi_bits
; ASM-NOT: fmove
; ASM: rts
  %x = select i1 %cond, float %a, float %b
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}

declare i32 @llvm.experimental.constrained.fptosi.i32.f64(double, metadata)
define i32 @selected_double(i1 %cond, double %a, double %b) strictfp #0 {
; ASM-LABEL: selected_double:
; ASM-NOT: fmove
; ASM: jsr {{.*}}__m68k_strict_fixdfsi_bits
; ASM-NOT: fmove
; ASM: rts
  %x = select i1 %cond, double %a, double %b
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f64(double %x, metadata !"fpexcept.strict")
  ret i32 %r
}

define i32 @selected_bitcast_leaf(i1 %cond, float %a, float %b) strictfp #0 {
; ASM-LABEL: selected_bitcast_leaf:
; ASM-NOT: fmove
; ASM: jsr {{.*}}__m68k_strict_fixsfsi_bits
; ASM-NOT: fmove
; ASM: rts
  %ai = bitcast float %a to i32
  %bi = bitcast float %b to i32
  %as = bitcast i32 %ai to float
  %bs = bitcast i32 %bi to float
  %x = select i1 %cond, float %as, float %bs
  %r = call i32 @llvm.experimental.constrained.fptosi.i32.f32(float %x, metadata !"fpexcept.strict")
  ret i32 %r
}
