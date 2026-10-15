// RUN: %clang_cc1 -std=gnu11 -fgnu-incomplete-extern-arrays -emit-pch -o %t.pch %S/Inputs/gnu-incomplete-extern-arrays.h
// RUN: %clang_cc1 -std=gnu11 -fgnu-incomplete-extern-arrays -include-pch %t.pch -fsyntax-only %s
// RUN: not %clang_cc1 -std=gnu11 -include-pch %t.pch -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=MISMATCH

struct PCHIncomplete {
  int value;
};

int read_pch_item(void) { return pch_items[0].value; }

// MISMATCH: error: GNU C extern arrays may have incomplete record element types was enabled in precompiled file '{{.*}}' but is currently disabled
