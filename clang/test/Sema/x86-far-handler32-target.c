// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -ffreestanding -std=c23 \
// RUN:   -fsyntax-only -verify=X64 %s
// RUN: %clang_cc1 -triple i386-windows-gnu -ffreestanding -std=c23 \
// RUN:   -fsyntax-only -verify=COFF %s

// X64-warning@+2 {{unknown attribute 'clang::x86_far_handler32' ignored}}
// COFF-error@+1 {{x86 far-handler function requires a freestanding i386 ELF target}}
[[clang::x86_far_handler32]] void handler(void);
