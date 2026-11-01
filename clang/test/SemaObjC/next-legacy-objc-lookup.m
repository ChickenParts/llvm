// RUN: %clang_cc1 -fnext-legacy-objc -fno-builtin -fsyntax-only -verify=legacy %s
// legacy-no-diagnostics
// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -verify=legacy %s
// RUN: %clang_cc1 -std=c23 -fnext-legacy-objc -fno-builtin -fsyntax-only -verify=legacy %s
// RUN: %clang_cc1 -std=gnu89 -fno-builtin -fsyntax-only -verify=strict %s
// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -DVISIBLE -verify=visible %s
// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -DAFTER -verify=after %s
// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -DCOMPAT -verify=legacy %s

#ifdef VISIBLE
extern int objc_getClass(int); // visible-note {{passing argument to parameter here}}
id visible(void) { return objc_getClass("Root"); } // visible-error {{incompatible pointer to integer conversion}} visible-error {{incompatible integer to pointer conversion}}
#else
id lookup(void) { return objc_getClass("Root"); } // after-note {{previous implicit declaration is here}} strict-error {{incompatible integer to pointer conversion}}
id meta(void) { return objc_getMetaClass("Root"); } // strict-error {{incompatible integer to pointer conversion}}
#ifdef AFTER
extern int objc_getClass(int); // after-error {{conflicting types for 'objc_getClass'}}
#elif defined(COMPAT)
extern id objc_getClass(const char *);
#endif
#endif
