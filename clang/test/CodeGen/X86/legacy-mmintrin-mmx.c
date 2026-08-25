// RUN: %clang -target i386-none-elf -march=pentium-mmx -ffreestanding \
// RUN:   -nostdinc -isystem %S/../../../lib/Headers -O2 -S -o - %s \
// RUN:   | FileCheck %s

#include <mmintrin.h>

_Static_assert(sizeof(int) == 4, "legacy MMX builtins use the i386 int ABI");
_Static_assert(sizeof(__m64) == 8, "MMX register width changed");

// CHECK-LABEL: legacy_add_bytes:
// CHECK: paddb
// CHECK-NOT: xmm
__m64 legacy_add_bytes(__m64 a, __m64 b) { return _mm_add_pi8(a, b); }

// CHECK-LABEL: legacy_pack_words:
// CHECK: packsswb
// CHECK-NOT: xmm
__m64 legacy_pack_words(__m64 a, __m64 b) { return _mm_packs_pi16(a, b); }

// CHECK-LABEL: legacy_extract_dword:
// CHECK-NOT: xmm
int legacy_extract_dword(__m64 a) { return _mm_cvtsi64_si32(a); }

// CHECK-LABEL: legacy_finish:
// CHECK: emms
void legacy_finish(void) { _mm_empty(); }
