// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -ffreestanding \
// RUN:   -nostdinc -isystem %S/../../../lib/Headers -O2 -S -o - %s \
// RUN:   | FileCheck %s --check-prefixes=CHECK,IA16

#include <mmintrin.h>

_Static_assert(sizeof(int) == 2, "IA-16 int width changed");
_Static_assert(sizeof(long) == 4, "IA-16 long must model an MMX dword lane");
_Static_assert(sizeof(__m64) == 8, "MMX register width changed");
_Static_assert(sizeof(__v2si) == 8, "two IA-16 long lanes must fill one MMX reg");

// CHECK-LABEL: add_bytes:
// CHECK: paddb
// CHECK-NOT: xmm
__m64 add_bytes(__m64 a, __m64 b) { return _mm_add_pi8(a, b); }

// CHECK-LABEL: multiply_add_words:
// CHECK: pmaddwd
// CHECK-NOT: xmm
__m64 multiply_add_words(__m64 a, __m64 b) { return _mm_madd_pi16(a, b); }

// CHECK-LABEL: shift_words:
// CHECK: psllw
// CHECK-NOT: xmm
__m64 shift_words(__m64 a, int count) { return _mm_slli_pi16(a, count); }

// CHECK-LABEL: pack_words:
// CHECK: packsswb
// CHECK-NOT: xmm
__m64 pack_words(__m64 a, __m64 b) { return _mm_packs_pi16(a, b); }

// CHECK-LABEL: and_not:
// CHECK: pandn
// CHECK-NOT: xmm
__m64 and_not(__m64 a, __m64 b) { return _mm_andnot_si64(a, b); }

// CHECK-LABEL: finish_mmx:
// CHECK: emms
void finish_mmx(void) { _mm_empty(); }
