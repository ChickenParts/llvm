// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu89 -verify=expected,default -fsyntax-only %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu89 -fnext-pointer-target-qualifier-compat -verify=expected,compat -fsyntax-only %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -x objective-c -std=gnu89 -fnext-pointer-target-qualifier-compat -verify=expected,compat -fsyntax-only %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu89 -pedantic -fnext-pointer-target-qualifier-compat -verify=expected,default -fsyntax-only %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu89 -pedantic-errors -fnext-pointer-target-qualifier-compat -verify=expected,default -fsyntax-only %s

static void callback(void) {}

static const void (*dispatch[])(void) = { callback }; // default-error {{incompatible function pointer types}}
struct operation { void (*proc)(void); };
static struct operation current;
void select_entry(void) { current.proc = dispatch[0]; } // default-error {{incompatible function pointer types}}
void replace_entry(void) { dispatch[0] = callback; } // default-error {{incompatible function pointer types}}
void call_entry(void) { dispatch[0](); }

// Compatibility is limited to qualified-void return differences. The
// function signature and calling convention still have to match.
static void callback_with_arg(int);
static const void (*wrong_parameters)(void) = callback_with_arg; // expected-error {{incompatible function pointer types}}
static int (*wrong_return)(void) = callback; // expected-error {{incompatible function pointer types}}
static const void (*wrong_variadic)(int, ...) = callback_with_arg; // expected-error {{incompatible function pointer types}}

static void __attribute__((sysv_abi)) sysv_callback(void);
static const void (__attribute__((ms_abi)) *wrong_calling_convention)(void) = sysv_callback; // expected-error {{incompatible function pointer types}}

// The pointer object itself remains const even when function-target CV is
// ignored by the NeXT compatibility rule.
static void (*const fixed_callback)(void) = callback; // expected-note {{variable 'fixed_callback' declared const here}}
void modify_fixed_callback(void) {
  fixed_callback = callback; // expected-error {{cannot assign to variable 'fixed_callback' with const-qualified type}}
}

extern void stop_first_volatile(void); // default-note {{previous declaration is here}}
extern volatile void stop_first_volatile(void); // default-error {{conflicting types for 'stop_first_volatile'}}

extern volatile void stop_last_volatile(void); // default-note {{previous declaration is here}}
extern void stop_last_volatile(void); // default-error {{conflicting types for 'stop_last_volatile'}}
