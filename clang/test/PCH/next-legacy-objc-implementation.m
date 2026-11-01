// RUN: %clang_cc1 -x objective-c-header -fnext-legacy-objc -emit-pch -o %t.pch %S/Inputs/next-legacy-objc-implementation.h
// RUN: %clang_cc1 -x objective-c -fnext-legacy-objc -include-pch %t.pch -fsyntax-only -verify %s
// expected-no-diagnostics

static int helper(RetainedRoot *p) { return p->value; }
