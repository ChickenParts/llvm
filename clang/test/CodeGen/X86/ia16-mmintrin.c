// RUN: split-file %s %t
// RUN: %clang -target ia16-none-elf -march=pentium-mmx -ffreestanding -O2 \
// RUN:   -c %t/global.c -o %t/global.o
// RUN: llvm-objdump --triple=ia16-none-elf -d %t/global.o | FileCheck %s --check-prefix=GLOBAL
// RUN: %clang -target ia16-none-elf -march=80586 -ffreestanding -O2 \
// RUN:   -c %t/attribute.c -o %t/attribute.o
// RUN: llvm-objdump --triple=ia16-none-elf -d %t/attribute.o | FileCheck %s --check-prefix=ATTR
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -ffreestanding \
// RUN:   -fsyntax-only %t/include-only.c
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80586 -ffreestanding \
// RUN:   -fsyntax-only -x c++ -std=c++17 %t/attribute.cpp
// RUN: %clang -target x86_64-none-elf -mmmx -ffreestanding -fsyntax-only \
// RUN:   %t/generic.c

// Direct <mmintrin.h> must select the IA-16 implementation rather than the
// SSE2-backed generic header.  Object emission also drives the final historical
// opcode-floor checker.
// GLOBAL-LABEL: <standard_add>:
// GLOBAL-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// GLOBAL-NOT: %xmm
// GLOBAL: paddw
// GLOBAL: emms
// GLOBAL-LABEL: <historical_add>:
// GLOBAL-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// GLOBAL-NOT: %xmm
// GLOBAL: paddw
// GLOBAL: emms

// The header remains visible with a scalar Pentium translation-unit CPU, and a
// function-local target("mmx") attribute enables the actual instruction path.
// ATTR-LABEL: <attributed_add>:
// ATTR-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// ATTR-NOT: %xmm
// ATTR: paddw
// ATTR: emms

//--- global.c
#include <mmintrin.h>

_Static_assert(_Alignof(__m64) == 2, "IA-16 __m64 ABI alignment");
_Static_assert(_Alignof(__v2si) == 2, "IA-16 MMX lane alignment");

void standard_add(__m64 *out, const __m64 *left, const __m64 *right) {
  *out = _mm_add_pi16(*left, *right);
  _mm_empty();
}

void historical_add(__m64 *out, const __m64 *left, const __m64 *right) {
  *out = _m_paddw(*left, *right);
  _m_empty();
}

//--- attribute.c
#include <x86intrin.h>

__attribute__((target("mmx")))
void attributed_add(__m64 *out, const __m64 *left, const __m64 *right) {
  *out = _mm_add_pi16(*left, *right);
  _mm_empty();
}

//--- include-only.c
#include <mmintrin.h>
#include <x86intrin.h>

_Static_assert(_Alignof(__m64) == 2, "IA-16 __m64 ABI alignment");

//--- attribute.cpp
#include <mmintrin.h>

static_assert(alignof(__m64) == 2, "IA-16 __m64 ABI alignment");

__attribute__((target("mmx")))
void attributed_cpp(__m64 *out, const __m64 *left, const __m64 *right) {
  *out = _mm_xor_si64(*left, *right);
  _mm_empty();
}

//--- generic.c
#include <mmintrin.h>

_Static_assert(_Alignof(__m64) == 8,
               "ordinary x86 mmintrin.h must retain its ABI");

void generic_x86_add(__m64 *out, const __m64 *left, const __m64 *right) {
  *out = _mm_add_pi16(*left, *right);
}
