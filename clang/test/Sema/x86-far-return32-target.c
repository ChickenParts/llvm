// RUN: %clang_cc1 -triple i386-unknown-none-elf -ffreestanding \
// RUN:   -fsyntax-only %s
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -ffreestanding \
// RUN:   -fsyntax-only -verify=X64 %s
// RUN: %clang_cc1 -triple i386-pc-windows-gnu -ffreestanding \
// RUN:   -fsyntax-only -verify=COFF %s

// X64-warning@+2 {{unknown attribute 'clang::x86_far_return32' ignored}}
// COFF-error@+1 {{x86 far-return function requires a freestanding i386 ELF target}}
[[clang::x86_far_return32]] void state_noop(void) {}
// X64-warning@+2 {{unknown attribute 'clang::x86_far_return32' ignored}}
// COFF-error@+1 {{x86 far-return function requires a freestanding i386 ELF target}}
[[clang::x86_far_return32]] void state_noop_coff(void) {}
