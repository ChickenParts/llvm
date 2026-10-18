// RUN: %clang_cc1 -std=gnu89 -Wno-implicit-function-declaration -fgnu-implicit-function-redeclarations -emit-pch -o %t.pch %S/Inputs/gnu-implicit-function-redeclarations.h
// RUN: %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -fgnu-implicit-function-redeclarations -include-pch %t.pch -fsyntax-only %s
// RUN: not %clang_cc1 -std=gnu89 -include-pch %t.pch -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=DISABLED
// RUN: %clang_cc1 -std=gnu89 -Wno-implicit-function-declaration -emit-pch -o %t.default.pch %S/Inputs/gnu-implicit-function-redeclarations.h
// RUN: not %clang_cc1 -std=gnu89 -fgnu-implicit-function-redeclarations -include-pch %t.default.pch -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=ENABLED
void use_pch(void) {
  extern char *pch_target(short);
  (void)pch_target(2);
}
// DISABLED: error: GNU C scoped implicit function redeclarations was enabled in precompiled file '{{.*}}' but is currently disabled
// ENABLED: error: GNU C scoped implicit function redeclarations was disabled in precompiled file '{{.*}}' but is currently enabled
