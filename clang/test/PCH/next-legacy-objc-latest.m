// RUN: %clang_cc1 -x objective-c-header -fnext-legacy-objc -emit-pch -o %t.pch %S/Inputs/next-legacy-objc-latest.h
// RUN: %clang_cc1 -x objective-c -fnext-legacy-objc -include-pch %t.pch -fsyntax-only -verify %s

static int latest(Latest *p) { return p->value; }
static int earlier(Earlier *p) { return p->value; } // expected-error {{instance variable 'value' is protected}}
