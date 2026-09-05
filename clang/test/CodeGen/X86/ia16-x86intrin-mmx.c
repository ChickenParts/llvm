// RUN: %clang -target ia16-none-elf -march=80586 -mmmx -ffreestanding -O2 \
// RUN:   -S %s -o - | FileCheck %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80586 -target-feature +mmx \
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

// CHECK-LABEL: clear_mmx:
// CHECK: emms
void clear_mmx(void) { _mm_empty(); }
