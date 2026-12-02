// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model small -std=c23 -ffreestanding -fsyntax-only %s
// REQUIRES: x86-registered-target

#include <ia16intrin.h>

_Static_assert(X86_OWNED_CPL3_INTERRUPT32_TABLE_STRIDE == 7,
               "CPL3 vector table stride");
_Static_assert(X86_OWNED_CPL3_INTERRUPT32_TABLE_ENTRIES == 256,
               "CPL3 vector table bound");
