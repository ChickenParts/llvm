// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -ffreestanding -O2 \
// RUN:   -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium-mmx \
// RUN:   -ffreestanding -fsyntax-only -x c++ -std=c++17 %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -target-cpu x86-64 \
// RUN:   -target-feature +mmx -target-feature +sse2 -ffreestanding \
// RUN:   -fsyntax-only %s

#include <mmintrin.h>
#include <x86intrin.h>

// CHECK-LABEL: add_words:
// CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// CHECK: paddw
// CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
void add_words(__m64 *out, const __m64 *left, const __m64 *right) {
  *out = _mm_add_pi16(*left, *right);
}

// CHECK-LABEL: multiply_words:
// CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// CHECK: pmullw
// CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
void multiply_words(__m64 *out, const __m64 *left, const __m64 *right) {
  *out = _mm_mullo_pi16(*left, *right);
}

// CHECK-LABEL: clear_mmx:
// CHECK: emms
void clear_mmx(void) { _mm_empty(); }
