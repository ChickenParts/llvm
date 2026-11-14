; REQUIRES: m68k-registered-target
; RUN: %clang -target m68k-linux-gnu -mcpu=M68040 -mhard-float -O2 -S -emit-llvm -x ir %s -o - | FileCheck %s --check-prefix=HARD
; RUN: %clang -target m68k-linux-gnu -mcpu=M68040 -mhard-float -O2 -flto=thin -c -x ir %s -o %t.thin.bc
; RUN: llvm-dis %t.thin.bc -o - | FileCheck %s --check-prefix=HARD
; RUN: llc -mcpu=M68000 %t.thin.bc -o - | FileCheck %s --check-prefix=ASM
; RUN: %clang -target m68k-linux-gnu -mcpu=M68040 -mhard-float -O2 -flto=full -c -x ir %s -o %t.full.bc
; RUN: llc -mcpu=M68000 %t.full.bc -o - | FileCheck %s --check-prefix=ASM
; RUN: %clang_cc1 -triple m68k-linux-gnu -target-cpu M68040 -target-feature +native-fpu -target-feature +isa-68882 -O2 -emit-llvm -x ir %s -o - | FileCheck %s --check-prefix=NATIVE
;
; The live TM has these defaults when preparing LLVM IR. Preserve them for a
; later LTO backend, including definitions that need no FP preparation, while
; retaining explicit function attributes independently (even empty features).
target triple = "m68k-unknown-linux-gnu"

define float @fp(ptr %p) {
; HARD: define float @fp(ptr %p) {{.*}}#[[FP:[0-9]+]]
; NATIVE: define float @fp(ptr %p) {{.*}}#[[FP:[0-9]+]]
; ASM-LABEL: fp:
; ASM: fmovem.x
  %v = call float asm sideeffect "fmovem.x ($1), %fp0", "={fp0},a,~{memory}"(ptr %p)
  ret float %v
}

define float @ordinary(float %v) {
; HARD: define float @ordinary(float {{.*}}) {{.*}}#[[ORD:[0-9]+]]
  ret float %v
}

define i32 @explicit_soft(i32 %v) "target-cpu"="M68000" "target-features"="-hard-float-abi,-native-fpu" {
; HARD: define i32 @explicit_soft(i32 {{.*}}) {{.*}}#[[SOFT:[0-9]+]]
  ret i32 %v
}

define i32 @explicit_cpu(i32 %v) "target-cpu"="M68060" {
; HARD: define i32 @explicit_cpu(i32 {{.*}}) {{.*}}#[[CPU:[0-9]+]]
  ret i32 %v
}

define i32 @explicit_features(i32 %v) "target-features"="+isa-68882,+native-fpu" {
; HARD: define i32 @explicit_features(i32 {{.*}}) {{.*}}#[[FEATURES:[0-9]+]]
  ret i32 %v
}

define i32 @empty_features(i32 %v) "target-cpu"="M68000" "target-features"="" {
; HARD: define i32 @empty_features(i32 {{.*}}) {{.*}}#[[EMPTY:[0-9]+]]
  ret i32 %v
}

; HARD-DAG: attributes #[[FP]] = { {{.*}}"target-cpu"="M68040" "target-features"="{{[^"]*}}+hard-float-abi{{[^"]*}}" }
; HARD-DAG: attributes #[[ORD]] = { {{.*}}"target-cpu"="M68040" "target-features"="{{[^"]*}}+hard-float-abi{{[^"]*}}" }
; HARD-DAG: attributes #[[SOFT]] = { {{.*}}"target-cpu"="M68000" "target-features"="-hard-float-abi,-native-fpu" }
; HARD-DAG: attributes #[[CPU]] = { {{.*}}"target-cpu"="M68060" "target-features"="{{[^"]*}}+hard-float-abi{{[^"]*}}" }
; HARD-DAG: attributes #[[FEATURES]] = { {{.*}}"target-cpu"="M68040" "target-features"="+isa-68882,+native-fpu" }
; HARD-DAG: attributes #[[EMPTY]] = { {{.*}}"target-cpu"="M68000" "target-features" }
; NATIVE: attributes #[[FP]] = { {{.*}}"target-cpu"="M68040" "target-features"="{{[^"]*}}+native-fpu{{[^"]*}}" }
