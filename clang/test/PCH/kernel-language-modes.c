// RUN: %clang_cc1 -fgnu-conditional-lvalues -emit-pch -o %t.cond.pch %S/Inputs/kernel-language-modes.h
// RUN: %clang_cc1 -fgnu-conditional-lvalues -include-pch %t.cond.pch -fsyntax-only %s
// RUN: not %clang_cc1 -include-pch %t.cond.pch -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=COND
// RUN: %clang_cc1 -fnext-argument-evaluation-order -emit-pch -o %t.order.pch %S/Inputs/kernel-language-modes.h
// RUN: %clang_cc1 -fnext-argument-evaluation-order -include-pch %t.order.pch -fsyntax-only %s
// RUN: not %clang_cc1 -include-pch %t.order.pch -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=ORDER
int use_pch(void) { return kernel_language_modes_pch(); }
// COND: error: GNU C conditional destinations in simple assignments was enabled in precompiled file '{{.*}}' but is currently disabled
// ORDER: error: NeXT C right-to-left argument evaluation was enabled in precompiled file '{{.*}}' but is currently disabled
