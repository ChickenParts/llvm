// RUN: %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -fgnu-knr-calls -emit-pch -o %t.pch %S/Inputs/gnu-knr-calls.h
// RUN: %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -fgnu-knr-calls -include-pch %t.pch -fsyntax-only %s
// RUN: not %clang_cc1 -std=gnu89 -Wno-deprecated-non-prototype -include-pch %t.pch -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=MISMATCH

int read_pch_function(void) { return pch_take_double(7); }

// MISMATCH: error: GNU calls to old-style definitions use default argument promotions was enabled in precompiled file '{{.*}}' but is currently disabled
