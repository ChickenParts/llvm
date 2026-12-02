// RUN: %clang_cc1 -triple i386-none-elf -ffreestanding -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple i386-none-elf -std=c23 -fsyntax-only -verify=target %s
// RUN: %clang_cc1 -triple x86_64-none-elf -ffreestanding -std=c23 -fsyntax-only -verify=arch %s
// RUN: %clang_cc1 -triple i386-pc-windows-msvc -ffreestanding -std=c23 -fsyntax-only -verify=target %s

#if !__STDC_HOSTED__ && defined(__i386__) && defined(__ELF__)
[[clang::x86_cpl3_interrupt_thunk(0x31)]]
void resume_provider(void);
void resume_provider(void) {}

typedef __typeof__(resume_provider) thunk_type;
void indirect(thunk_type *thunk) {
  thunk(); // expected-error {{cannot be called as an ordinary C function}}
}

void *address(void) { return (void *)&resume_provider; }
void call(void) {
  resume_provider(); // expected-error {{cannot be called as an ordinary C function}}
}

[[clang::x86_cpl3_interrupt_thunk(256)]] // expected-error {{vector must be in the range [0, 255]}}
void out_of_range(void);
[[clang::x86_cpl3_interrupt_thunk(0x31)]] // expected-error {{requires a non-inline void function with no parameters}}
void wrong_signature(int);
[[clang::x86_cpl3_interrupt_thunk(0x31)]]
void nonempty(void) { return; } // expected-error {{must have an empty body}}
[[clang::x86_cpl3_interrupt_thunk(0x31)]]
inline void inline_thunk(void) {} // expected-error {{requires a non-inline void function with no parameters}}
[[clang::x86_cpl3_interrupt_thunk(0x31)]] void mismatched(void);
[[clang::x86_cpl3_interrupt_thunk(0x32)]]
void mismatched(void) {} // expected-error {{redeclaration does not match}}

[[clang::x86_cpl3_interrupt_thunk(0x31)]]
[[clang::x86_cpl3_interrupt_thunk(0x32)]] // expected-error {{redeclaration does not match}}
void conflicting_attributes(void) {}
#elif defined(__i386__)
[[clang::x86_cpl3_interrupt_thunk(0x31)]] // target-error {{requires a freestanding i386 ELF target}}
void wrong_target(void);
#else
[[clang::x86_cpl3_interrupt_thunk(0x31)]] // arch-warning {{unknown attribute}}
void wrong_arch(void);
#endif
