; RUN: split-file %s %t
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/return.ll 2>&1 | FileCheck --check-prefix=RETURN %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/odd-aggregate.ll 2>&1 | FileCheck --check-prefix=ODD %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/large-aggregate.ll 2>&1 | FileCheck --check-prefix=LARGE %s
; RUN: not --crash llc -mtriple=m68k-apple-classic -o /dev/null \
; RUN:   %t/aligned-aggregate.ll 2>&1 | FileCheck --check-prefix=ALIGNED %s

; RETURN: LLVM ERROR: classic Macintosh Pascal return values are not supported yet
; ODD: LLVM ERROR: classic Macintosh Pascal odd-sized by-value aggregate arguments are not supported
; LARGE: LLVM ERROR: classic Macintosh Pascal by-value aggregate arguments larger than 256 bytes are not supported
; ALIGNED: LLVM ERROR: classic Macintosh Pascal by-value aggregate arguments require at most two-byte alignment

;--- return.ll

define m68k_rtdcc i16 @unsupported_return(i16 %value) {
entry:
  ret i16 %value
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
