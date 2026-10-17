// RUN: %clang_cc1 -std=gnu89 -fgnu-escaped-hash -emit-pch -o %t.pch %S/Inputs/gnu-escaped-hash.h
// RUN: %clang_cc1 -std=gnu89 -fgnu-escaped-hash -include-pch %t.pch -E -P %S/Inputs/gnu-escaped-hash-use.c | FileCheck %s --check-prefix=EXPANSION
// RUN: not %clang_cc1 -std=gnu89 -include-pch %t.pch -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=MISMATCH

int pch_hash_mode_mismatch(void) { return 0; }

// EXPANSION: #0
// EXPANSION-NEXT: #word
// MISMATCH: error: GNU escaped hash characters in macro replacement lists was enabled in precompiled file '{{.*}}' but is currently disabled
