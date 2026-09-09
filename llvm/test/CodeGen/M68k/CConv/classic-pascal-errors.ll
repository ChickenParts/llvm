; RUN: split-file %s %t
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/i1-result.ll 2>&1 | FileCheck --check-prefix=RESULT %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/i128-result.ll 2>&1 | FileCheck --check-prefix=RESULT %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/fp128-result.ll 2>&1 | FileCheck --check-prefix=RESULT %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/fp128-parameter.ll 2>&1 | FileCheck --check-prefix=FP-PARAM %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/i128-parameter.ll 2>&1 | FileCheck --check-prefix=SPLIT-PARAM %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/musttail.ll 2>&1 | FileCheck --check-prefix=MUSTTAIL %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/musttail-floating.ll 2>&1 | FileCheck --check-prefix=FP-MUSTTAIL %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/musttail-wide.ll 2>&1 | FileCheck --check-prefix=WIDE-MUSTTAIL %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/odd-aggregate.ll 2>&1 | FileCheck --check-prefix=ODD %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/large-aggregate.ll 2>&1 | FileCheck --check-prefix=LARGE %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/aligned-aggregate.ll 2>&1 | FileCheck --check-prefix=ALIGNED %s

; RESULT: LLVM ERROR: classic Macintosh Pascal direct results currently
; RESULT-SAME: support 8-, 16-, 32-, or 64-bit integers, pointers, float,
; RESULT-SAME: and double
; FP-PARAM: LLVM ERROR: classic Macintosh Pascal floating parameters support
; FP-PARAM-SAME: only float and double through caller-owned Extended temporaries
; SPLIT-PARAM: LLVM ERROR: classic Macintosh Pascal split arguments are not supported
; MUSTTAIL: LLVM ERROR: classic Macintosh Pascal calls with result slots do not support musttail
; FP-MUSTTAIL: LLVM ERROR: classic Macintosh Pascal calls with floating
; FP-MUSTTAIL-SAME: parameters do not support musttail
; WIDE-MUSTTAIL: LLVM ERROR: classic Macintosh Pascal calls with 64-bit
; WIDE-MUSTTAIL-SAME: integer parameters do not support musttail
; ODD: LLVM ERROR: classic Macintosh Pascal odd-sized by-value aggregate arguments are not supported
; LARGE: LLVM ERROR: classic Macintosh Pascal by-value aggregate arguments larger than 256 bytes are not supported
; ALIGNED: LLVM ERROR: classic Macintosh Pascal by-value aggregate arguments require at most two-byte alignment

;--- i1-result.ll

define m68k_rtdcc i1 @unsupported_i1_result() {
entry:
  ret i1 true
}

;--- i128-result.ll

define m68k_rtdcc i128 @unsupported_i128_result() {
entry:
  ret i128 0
}

;--- fp128-result.ll

define m68k_rtdcc fp128 @unsupported_fp128_result() {
entry:
  ret fp128 0xL00000000000000000000000000000000
}

;--- fp128-parameter.ll

define m68k_rtdcc void @unsupported_fp128_parameter(fp128 %value) {
entry:
  ret void
}

;--- i128-parameter.ll

define m68k_rtdcc void @unsupported_i128_parameter(i128 %value) {
entry:
  ret void
}

;--- musttail.ll

declare m68k_rtdcc i16 @pascal_result_callee(i16)

define m68k_rtdcc i16 @unsupported_musttail(i16 %value) {
entry:
  %result = musttail call m68k_rtdcc i16 @pascal_result_callee(i16 %value)
  ret i16 %result
}

;--- musttail-floating.ll

declare m68k_rtdcc void @pascal_float_parameter_callee(float)

define m68k_rtdcc void @unsupported_floating_musttail(float %value) {
entry:
  musttail call m68k_rtdcc void @pascal_float_parameter_callee(float %value)
  ret void
}

;--- musttail-wide.ll

declare m68k_rtdcc void @pascal_wide_parameter_callee(i64)

define m68k_rtdcc void @unsupported_wide_musttail(i64 %value) {
entry:
  musttail call m68k_rtdcc void @pascal_wide_parameter_callee(i64 %value)
  ret void
}

;--- odd-aggregate.ll

%Odd = type { i8, i8, i8 }

define m68k_rtdcc void @unsupported_odd(
    ptr byval(%Odd) align 1 %value) {
entry:
  ret void
}

;--- large-aggregate.ll

%Large = type { [258 x i8] }

define m68k_rtdcc void @unsupported_large(
    ptr byval(%Large) align 1 %value) {
entry:
  ret void
}

;--- aligned-aggregate.ll

%Aligned = type { i32 }

define m68k_rtdcc void @unsupported_alignment(
    ptr byval(%Aligned) align 4 %value) {
entry:
  ret void
}
