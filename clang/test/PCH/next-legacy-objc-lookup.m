// RUN: %clang_cc1 -x objective-c-header -fnext-legacy-objc -fno-builtin -emit-pch -o %t.pch %S/Inputs/next-legacy-objc-lookup.h
// RUN: %clang_cc1 -x objective-c -fnext-legacy-objc -fno-builtin -include-pch %t.pch -fsyntax-only -verify %s
// expected-no-diagnostics

id lookup_after_pch(void) { return objc_getClass("Root"); }
