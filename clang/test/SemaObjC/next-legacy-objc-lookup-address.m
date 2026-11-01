// RUN: %clang_cc1 -fnext-legacy-objc -fno-builtin -fsyntax-only -verify=legacy %s
// RUN: %clang_cc1 -fno-builtin -fsyntax-only -verify=strict %s
// legacy-no-diagnostics

id (*lookup)() = objc_getClass; // strict-error {{use of undeclared identifier 'objc_getClass'}}
