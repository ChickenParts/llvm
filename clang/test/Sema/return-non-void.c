/*
RUN: %clang_cc1 -Wreturn-type -std=c99 -fsyntax-only -verify=c99 %s
RUN: %clang_cc1 -Wreturn-type -std=c90 -fsyntax-only -verify=c90 %s
RUN: %clang_cc1 -Wreturn-type -std=c90 -pedantic-errors -fsyntax-only -verify=c90-pedantic %s
RUN: %clang_cc1 -Werror=return-mismatch -std=c90 -fsyntax-only -verify=c90-werror %s
RUN: %clang_cc1 -Wreturn-type -std=c2x -fsyntax-only -verify=c2x %s
RUN: %clang_cc1 -x objective-c -Wreturn-type -std=gnu89 -fsyntax-only -verify=objc89 %s
RUN: %clang_cc1 -x objective-c -Wreturn-type -std=gnu89 -pedantic-errors -fsyntax-only -verify=objc89-pedantic %s
*/

// RUN: %clang_cc1 -Wreturn-type -std=c99 -fsyntax-only -verify=c99 %s
// RUN: %clang_cc1 -Wreturn-type -std=c90 -fsyntax-only -verify=c90 %s
// RUN: %if cir-enabled %{ %clang_cc1 -fclangir -emit-cir -triple x86_64-unknown-linux-gnu -fclangir-analysis-warnings=return-type -Wreturn-type -std=c99 -verify=c99 %s -o /dev/null %}
// RUN: %if cir-enabled %{ %clang_cc1 -fclangir -emit-cir -triple x86_64-unknown-linux-gnu -fclangir-analysis-warnings=return-type -Wreturn-type -std=c90 -verify=c90 %s -o /dev/null %}

int foo(void) { return; } /* c99-error {{non-void function 'foo' should return a value}} */
/* c90-warning@-1 {{non-void function 'foo' should return a value}} */
/* c90-pedantic-warning@-2 {{non-void function 'foo' should return a value}} */
/* c90-werror-error@-3 {{non-void function 'foo' should return a value}} */
/* c2x-error@-4 {{non-void function 'foo' should return a value}} */
/* objc89-warning@-5 {{non-void function 'foo' should return a value}} */
/* objc89-pedantic-warning@-6 {{non-void function 'foo' should return a value}} */
