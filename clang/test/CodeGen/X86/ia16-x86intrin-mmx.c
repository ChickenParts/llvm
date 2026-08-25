// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -ffreestanding -O2 \
// RUN:   -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -mcpu=pentium_mmx -ffreestanding -O2 \
// RUN:   -c %s -o %t.underscore.o
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium-mmx \
// RUN:   -ffreestanding -fsyntax-only -x c++ -std=c++17 %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium_mmx \
// RUN:   -ffreestanding -fsyntax-only -x c++ -std=c++17 %s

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

// CHECK-LABEL: compare_bytes:
// CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// CHECK: pcmpeqb
// CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
void compare_bytes(__m64 *out, const __m64 *left, const __m64 *right) {
  *out = _mm_cmpeq_pi8(*left, *right);
}

// CHECK-LABEL: shift_words:
// CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// CHECK: psllw
// CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
void shift_words(__m64 *out, const __m64 *value) {
  *out = _mm_slli_pi16(*value, 3);
}

// Exercise the GNU MMX register constraint through the frontend adapter.
// CHECK-LABEL: keep_in_mmx:
// CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
void keep_in_mmx(__m64 *out, __m64 value) {
  __asm__ volatile("" : "+y"(value));
  *out = value;
}

// CHECK-LABEL: clear_mmx:
// CHECK: emms
void clear_mmx(void) { _mm_empty(); }
