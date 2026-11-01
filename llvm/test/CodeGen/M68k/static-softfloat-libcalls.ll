; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=static -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -relocation-model=static -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68040 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s --check-prefix=PIC
;
; Static calls to compiler-generated helpers must not use short PLT relocations.
; CHECK: R_68K_32 __adddf3
; CHECK: R_68K_32 __subdf3
; CHECK: R_68K_32 __gtdf2
; CHECK: R_68K_32 __floatsidf
; PIC: R_68K_PLT32 __adddf3
; PIC: R_68K_PLT32 __subdf3
; PIC: R_68K_PLT32 __gtdf2
; PIC: R_68K_PLT32 __floatsidf

define double @add(double %a, double %b) {
  %v = fadd double %a, %b
  ret double %v
}

define double @sub(double %a, double %b) {
  %v = fsub double %a, %b
  ret double %v
}

define i32 @cmp(double %a, double %b) {
  %v = fcmp ogt double %a, %b
  %r = zext i1 %v to i32
  ret i32 %r
}

define double @conv(i32 %a) {
  %v = sitofp i32 %a to double
  ret double %v
}
