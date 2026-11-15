; RUN: llc -O0 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefixes=CHECK,O0
; RUN: llc -O2 -verify-machineinstrs -mtriple=m68k-linux-gnu -mcpu=M68040 -mattr=+hard-float-abi < %s | FileCheck %s --check-prefixes=CHECK,O2
;
; Narrow scalar inputs use the existing i32 conversion helpers. The return
; extensions below make the low-width result semantics observable in codegen.
;
declare float @llvm.experimental.constrained.sitofp.f32.i1(i1, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i1(i1, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i1(i1, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i1(i1, metadata, metadata)
declare i1 @llvm.experimental.constrained.fptosi.i1.f32(float, metadata)
declare i1 @llvm.experimental.constrained.fptosi.i1.f64(double, metadata)
declare i1 @llvm.experimental.constrained.fptoui.i1.f32(float, metadata)
declare i1 @llvm.experimental.constrained.fptoui.i1.f64(double, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i7(i7, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i7(i7, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i7(i7, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i7(i7, metadata, metadata)
declare i7 @llvm.experimental.constrained.fptosi.i7.f32(float, metadata)
declare i7 @llvm.experimental.constrained.fptosi.i7.f64(double, metadata)
declare i7 @llvm.experimental.constrained.fptoui.i7.f32(float, metadata)
declare i7 @llvm.experimental.constrained.fptoui.i7.f64(double, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i8(i8, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i8(i8, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i8(i8, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i8(i8, metadata, metadata)
declare i8 @llvm.experimental.constrained.fptosi.i8.f32(float, metadata)
declare i8 @llvm.experimental.constrained.fptosi.i8.f64(double, metadata)
declare i8 @llvm.experimental.constrained.fptoui.i8.f32(float, metadata)
declare i8 @llvm.experimental.constrained.fptoui.i8.f64(double, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i16(i16, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i16(i16, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i16(i16, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i16(i16, metadata, metadata)
declare i16 @llvm.experimental.constrained.fptosi.i16.f32(float, metadata)
declare i16 @llvm.experimental.constrained.fptosi.i16.f64(double, metadata)
declare i16 @llvm.experimental.constrained.fptoui.i16.f32(float, metadata)
declare i16 @llvm.experimental.constrained.fptoui.i16.f64(double, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i24(i24, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i24(i24, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i24(i24, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i24(i24, metadata, metadata)
declare i24 @llvm.experimental.constrained.fptosi.i24.f32(float, metadata)
declare i24 @llvm.experimental.constrained.fptosi.i24.f64(double, metadata)
declare i24 @llvm.experimental.constrained.fptoui.i24.f32(float, metadata)
declare i24 @llvm.experimental.constrained.fptoui.i24.f64(double, metadata)
declare float @llvm.experimental.constrained.sitofp.f32.i31(i31, metadata, metadata)
declare double @llvm.experimental.constrained.sitofp.f64.i31(i31, metadata, metadata)
declare float @llvm.experimental.constrained.uitofp.f32.i31(i31, metadata, metadata)
declare double @llvm.experimental.constrained.uitofp.f64.i31(i31, metadata, metadata)
declare i31 @llvm.experimental.constrained.fptosi.i31.f32(float, metadata)
declare i31 @llvm.experimental.constrained.fptosi.i31.f64(double, metadata)
declare i31 @llvm.experimental.constrained.fptoui.i31.f32(float, metadata)
declare i31 @llvm.experimental.constrained.fptoui.i31.f64(double, metadata)

define i32 @si1_to_f32(i1 %value) strictfp {
; CHECK-LABEL: si1_to_f32:
; O0: and.l #1, [[O0_SI1_DREG:%d[0-7]]]
; O0: neg.l [[O0_SI1_DREG]]
; O2: and.l #1, [[O2_SI1_DREG:%d[0-7]]]
; O2: neg.l [[O2_SI1_DREG]]
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i1(i1 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @si1_to_f64(i1 %value) strictfp {
; CHECK-LABEL: si1_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i1(i1 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @ui1_to_f32(i1 %value) strictfp {
; CHECK-LABEL: ui1_to_f32:
; O0: and.l #1, [[O0_UI1_DREG:%d[0-7]]]
; O0-NOT: neg.l
; O2: and.l #1, [[O2_UI1_DREG:%d[0-7]]]
; O2-NOT: neg.l
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i1(i1 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @ui1_to_f64(i1 %value) strictfp {
; CHECK-LABEL: ui1_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i1(i1 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @si7_to_f32(i7 %value) strictfp {
; CHECK-LABEL: si7_to_f32:
; O0: moveq #25, [[O0_SI7_COUNT:%d[0-7]]]
; O0: lsl.l [[O0_SI7_COUNT]], [[O0_SI7_VALUE:%d[0-7]]]
; O0: asr.l [[O0_SI7_COUNT]], [[O0_SI7_VALUE]]
; O2: moveq #25, [[O2_SI7_COUNT:%d[0-7]]]
; O2: lsl.l [[O2_SI7_COUNT]], [[O2_SI7_VALUE:%d[0-7]]]
; O2: asr.l [[O2_SI7_COUNT]], [[O2_SI7_VALUE]]
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i7(i7 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @si7_to_f64(i7 %value) strictfp {
; CHECK-LABEL: si7_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i7(i7 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @ui7_to_f32(i7 %value) strictfp {
; CHECK-LABEL: ui7_to_f32:
; O0: and.l #127, [[O0_UI7_DREG:%d[0-7]]]
; O2: and.l #127, [[O2_UI7_DREG:%d[0-7]]]
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i7(i7 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @ui7_to_f64(i7 %value) strictfp {
; CHECK-LABEL: ui7_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i7(i7 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @si8_to_f32(i8 %value) strictfp {
; CHECK-LABEL: si8_to_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i8(i8 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @si8_to_f64(i8 %value) strictfp {
; CHECK-LABEL: si8_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i8(i8 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @ui8_to_f32(i8 %value) strictfp {
; CHECK-LABEL: ui8_to_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i8(i8 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @ui8_to_f64(i8 %value) strictfp {
; CHECK-LABEL: ui8_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i8(i8 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @si16_to_f32(i16 %value) strictfp {
; CHECK-LABEL: si16_to_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i16(i16 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @si16_to_f64(i16 %value) strictfp {
; CHECK-LABEL: si16_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i16(i16 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @ui16_to_f32(i16 %value) strictfp {
; CHECK-LABEL: ui16_to_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i16(i16 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @ui16_to_f64(i16 %value) strictfp {
; CHECK-LABEL: ui16_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i16(i16 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @si24_to_f32(i24 %value) strictfp {
; CHECK-LABEL: si24_to_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i24(i24 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @si24_to_f64(i24 %value) strictfp {
; CHECK-LABEL: si24_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i24(i24 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @ui24_to_f32(i24 %value) strictfp {
; CHECK-LABEL: ui24_to_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i24(i24 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @ui24_to_f64(i24 %value) strictfp {
; CHECK-LABEL: ui24_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i24(i24 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @si31_to_f32(i31 %value) strictfp {
; CHECK-LABEL: si31_to_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.sitofp.f32.i31(i31 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @si31_to_f64(i31 %value) strictfp {
; CHECK-LABEL: si31_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.sitofp.f64.i31(i31 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @ui31_to_f32(i31 %value) strictfp {
; CHECK-LABEL: ui31_to_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsisf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call float @llvm.experimental.constrained.uitofp.f32.i31(i31 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast float %fp to i32
  ret i32 %bits
}

define i64 @ui31_to_f64(i31 %value) strictfp {
; CHECK-LABEL: ui31_to_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_floatunsidf_raw
; CHECK-NOT: fmove.
; CHECK: rts
  %fp = call double @llvm.experimental.constrained.uitofp.f64.i31(i31 %value, metadata !"round.dynamic", metadata !"fpexcept.strict")
  %bits = bitcast double %fp to i64
  ret i64 %bits
}

define i32 @from_si1_f32(float %value) strictfp {
; CHECK-LABEL: from_si1_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i1 @llvm.experimental.constrained.fptosi.i1.f32(float %value, metadata !"fpexcept.strict")
  %extended = sext i1 %narrow to i32
  ret i32 %extended
}

define i32 @from_si1_f64(double %value) strictfp {
; CHECK-LABEL: from_si1_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i1 @llvm.experimental.constrained.fptosi.i1.f64(double %value, metadata !"fpexcept.strict")
  %extended = sext i1 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui1_f32(float %value) strictfp {
; CHECK-LABEL: from_ui1_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunssfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i1 @llvm.experimental.constrained.fptoui.i1.f32(float %value, metadata !"fpexcept.strict")
  %extended = zext i1 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui1_f64(double %value) strictfp {
; CHECK-LABEL: from_ui1_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunsdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i1 @llvm.experimental.constrained.fptoui.i1.f64(double %value, metadata !"fpexcept.strict")
  %extended = zext i1 %narrow to i32
  ret i32 %extended
}

define i32 @from_si7_f32(float %value) strictfp {
; CHECK-LABEL: from_si7_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; O0: moveq #25, [[O0_FPTOSI_I7_COUNT:%d[0-7]]]
; O0: lsl.l [[O0_FPTOSI_I7_COUNT]], [[O0_FPTOSI_I7_VALUE:%d[0-7]]]
; O0: asr.l [[O0_FPTOSI_I7_COUNT]], [[O0_FPTOSI_I7_VALUE]]
; O2: moveq #25, [[O2_FPTOSI_I7_COUNT:%d[0-7]]]
; O2: lsl.l [[O2_FPTOSI_I7_COUNT]], [[O2_FPTOSI_I7_VALUE:%d[0-7]]]
; O2: asr.l [[O2_FPTOSI_I7_COUNT]], [[O2_FPTOSI_I7_VALUE]]
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i7 @llvm.experimental.constrained.fptosi.i7.f32(float %value, metadata !"fpexcept.strict")
  %extended = sext i7 %narrow to i32
  ret i32 %extended
}

define i32 @from_si7_f64(double %value) strictfp {
; CHECK-LABEL: from_si7_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i7 @llvm.experimental.constrained.fptosi.i7.f64(double %value, metadata !"fpexcept.strict")
  %extended = sext i7 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui7_f32(float %value) strictfp {
; CHECK-LABEL: from_ui7_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunssfsi_bits
; O0: and.l #127, [[O0_FPTOUI_I7_DREG:%d[0-7]]]
; O2: and.l #127, [[O2_FPTOUI_I7_DREG:%d[0-7]]]
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i7 @llvm.experimental.constrained.fptoui.i7.f32(float %value, metadata !"fpexcept.strict")
  %extended = zext i7 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui7_f64(double %value) strictfp {
; CHECK-LABEL: from_ui7_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunsdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i7 @llvm.experimental.constrained.fptoui.i7.f64(double %value, metadata !"fpexcept.strict")
  %extended = zext i7 %narrow to i32
  ret i32 %extended
}

define i32 @from_si8_f32(float %value) strictfp {
; CHECK-LABEL: from_si8_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i8 @llvm.experimental.constrained.fptosi.i8.f32(float %value, metadata !"fpexcept.strict")
  %extended = sext i8 %narrow to i32
  ret i32 %extended
}

define i32 @from_si8_f64(double %value) strictfp {
; CHECK-LABEL: from_si8_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i8 @llvm.experimental.constrained.fptosi.i8.f64(double %value, metadata !"fpexcept.strict")
  %extended = sext i8 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui8_f32(float %value) strictfp {
; CHECK-LABEL: from_ui8_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunssfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i8 @llvm.experimental.constrained.fptoui.i8.f32(float %value, metadata !"fpexcept.strict")
  %extended = zext i8 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui8_f64(double %value) strictfp {
; CHECK-LABEL: from_ui8_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunsdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i8 @llvm.experimental.constrained.fptoui.i8.f64(double %value, metadata !"fpexcept.strict")
  %extended = zext i8 %narrow to i32
  ret i32 %extended
}

define i32 @from_si16_f32(float %value) strictfp {
; CHECK-LABEL: from_si16_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i16 @llvm.experimental.constrained.fptosi.i16.f32(float %value, metadata !"fpexcept.strict")
  %extended = sext i16 %narrow to i32
  ret i32 %extended
}

define i32 @from_si16_f64(double %value) strictfp {
; CHECK-LABEL: from_si16_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i16 @llvm.experimental.constrained.fptosi.i16.f64(double %value, metadata !"fpexcept.strict")
  %extended = sext i16 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui16_f32(float %value) strictfp {
; CHECK-LABEL: from_ui16_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunssfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i16 @llvm.experimental.constrained.fptoui.i16.f32(float %value, metadata !"fpexcept.strict")
  %extended = zext i16 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui16_f64(double %value) strictfp {
; CHECK-LABEL: from_ui16_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunsdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i16 @llvm.experimental.constrained.fptoui.i16.f64(double %value, metadata !"fpexcept.strict")
  %extended = zext i16 %narrow to i32
  ret i32 %extended
}

define i32 @from_si24_f32(float %value) strictfp {
; CHECK-LABEL: from_si24_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i24 @llvm.experimental.constrained.fptosi.i24.f32(float %value, metadata !"fpexcept.strict")
  %extended = sext i24 %narrow to i32
  ret i32 %extended
}

define i32 @from_si24_f64(double %value) strictfp {
; CHECK-LABEL: from_si24_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i24 @llvm.experimental.constrained.fptosi.i24.f64(double %value, metadata !"fpexcept.strict")
  %extended = sext i24 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui24_f32(float %value) strictfp {
; CHECK-LABEL: from_ui24_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunssfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i24 @llvm.experimental.constrained.fptoui.i24.f32(float %value, metadata !"fpexcept.strict")
  %extended = zext i24 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui24_f64(double %value) strictfp {
; CHECK-LABEL: from_ui24_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunsdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i24 @llvm.experimental.constrained.fptoui.i24.f64(double %value, metadata !"fpexcept.strict")
  %extended = zext i24 %narrow to i32
  ret i32 %extended
}

define i32 @from_si31_f32(float %value) strictfp {
; CHECK-LABEL: from_si31_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixsfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i31 @llvm.experimental.constrained.fptosi.i31.f32(float %value, metadata !"fpexcept.strict")
  %extended = sext i31 %narrow to i32
  ret i32 %extended
}

define i32 @from_si31_f64(double %value) strictfp {
; CHECK-LABEL: from_si31_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i31 @llvm.experimental.constrained.fptosi.i31.f64(double %value, metadata !"fpexcept.strict")
  %extended = sext i31 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui31_f32(float %value) strictfp {
; CHECK-LABEL: from_ui31_f32:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunssfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i31 @llvm.experimental.constrained.fptoui.i31.f32(float %value, metadata !"fpexcept.strict")
  %extended = zext i31 %narrow to i32
  ret i32 %extended
}

define i32 @from_ui31_f64(double %value) strictfp {
; CHECK-LABEL: from_ui31_f64:
; CHECK-NOT: fmove.
; CHECK: jsr {{.*}}__m68k_strict_fixunsdfsi_bits
; CHECK-NOT: fmove.
; CHECK: rts
  %narrow = call i31 @llvm.experimental.constrained.fptoui.i31.f64(double %value, metadata !"fpexcept.strict")
  %extended = zext i31 %narrow to i32
  ret i32 %extended
}
