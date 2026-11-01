// RUN: %clang_cc1 -fnext-legacy-objc -fno-builtin -fsyntax-only -verify=default %s
// RUN: %clang_cc1 -std=c23 -fnext-legacy-objc -fno-builtin -fsyntax-only -verify=c23 %s

id f(void) { return unrelated_lookup("Root"); } // default-error {{call to undeclared function 'unrelated_lookup'}} default-error {{incompatible integer to pointer conversion}} c23-error {{use of undeclared identifier 'unrelated_lookup'}}
