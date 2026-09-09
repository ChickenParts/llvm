; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -mattr=+x87 -target-abi=compact -O2 -verify-machineinstrs -filetype=obj %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -O0 %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -O0 -filetype=obj %s -o /dev/null

; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -target-abi=compact -O0 -verify-machineinstrs -filetype=obj %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -target-abi=large -O2 -verify-machineinstrs -filetype=obj %s -o /dev/null

; Unsigned word conversions cannot promote to an i32 register in IA-16.
; Zero-extend in memory and retain native x87 conversion across memory models.
define double @from_unsigned(i16 %x) {
; CHECK-LABEL: from_unsigned:
; CHECK: fildl
  %r = uitofp i16 %x to double
  ret double %r
}

define i16 @to_unsigned(double %x) {
; CHECK-LABEL: to_unsigned:
; CHECK: fist
  %r = fptoui double %x to i16
  ret i16 %r
}

; The strict conversion must preserve its chain and avoid extra FP operations.
define double @strict_from_unsigned(i16 %x) strictfp {
; CHECK-LABEL: strict_from_unsigned:
; CHECK: fildl
  %r = call double @llvm.experimental.constrained.uitofp.f64.i16(
      i16 %x, metadata !"round.dynamic", metadata !"fpexcept.strict")
  ret double %r
}

declare double @llvm.experimental.constrained.uitofp.f64.i16(i16, metadata, metadata)

define i16 @strict_to_unsigned(double %x) strictfp {
; CHECK-LABEL: strict_to_unsigned:
; CHECK: fist
  %r = call i16 @llvm.experimental.constrained.fptoui.i16.f64(
      double %x, metadata !"fpexcept.strict")
  ret i16 %r
}

declare i16 @llvm.experimental.constrained.fptoui.i16.f64(double, metadata)

define i16 @to_signed(double %x) {
; CHECK-LABEL: to_signed:
; CHECK: fist
  %r = fptosi double %x to i16
  ret i16 %r
}
