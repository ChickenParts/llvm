; RUN: split-file %s %t
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/i1-result.ll 2>&1 | FileCheck --check-prefix=RESULT %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/i64-result.ll 2>&1 | FileCheck --check-prefix=RESULT %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/fp128-result.ll 2>&1 | FileCheck --check-prefix=RESULT %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/float-parameter.ll 2>&1 | FileCheck --check-prefix=FP-PARAM %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/musttail.ll 2>&1 | FileCheck --check-prefix=MUSTTAIL %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/odd-aggregate.ll 2>&1 | FileCheck --check-prefix=ODD %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/large-aggregate.ll 2>&1 | FileCheck --check-prefix=LARGE %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/aligned-aggregate.ll 2>&1 | FileCheck --check-prefix=ALIGNED %s

; RESULT: LLVM ERROR: classic Macintosh Pascal direct results currently
; RESULT-SAME: support 8-, 16-, or 32-bit integer and pointer values plus float
; RESULT-SAME: and double
; FP-PARAM: LLVM ERROR: classic M68k Pascal calling convention currently
; FP-PARAM-SAME: supports only integer and pointer arguments up to 32 bits plus
; FP-PARAM-SAME: even-sized by-value aggregates
; MUSTTAIL: LLVM ERROR: classic Macintosh Pascal calls with result slots do not support musttail
; ODD: LLVM ERROR: classic Macintosh Pascal odd-sized by-value aggregate arguments are not supported
; LARGE: LLVM ERROR: classic Macintosh Pascal by-value aggregate arguments larger than 256 bytes are not supported
; ALIGNED: LLVM ERROR: classic Macintosh Pascal by-value aggregate arguments require at most two-byte alignment

;--- i1-result.ll

define m68k_rtdcc i1 @unsupported_i1_result() {
entry:
  ret i1 true
}

;--- i64-result.ll

define m68k_rtdcc i64 @unsupported_i64_result() {
entry:
  ret i64 0
}

;--- fp128-result.ll

define m68k_rtdcc fp128 @unsupported_fp128_result() {
entry:
  ret fp128 0xL00000000000000000000000000000000
}

;--- float-parameter.ll

define m68k_rtdcc void @unsupported_float_parameter(float %value) {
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
