// RUN: split-file %s %t
// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -ffreestanding \
// RUN:   -fsyntax-only %t/mmintrin-first.c
// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -ffreestanding \
// RUN:   -fsyntax-only %t/x86intrin-first.c
// RUN: %clang -target x86_64-unknown-linux-gnu -mmmx -msse2 -ffreestanding \
// RUN:   -fsyntax-only %t/mmintrin-first.c

//--- mmintrin-first.c
#include <mmintrin.h>
#include <x86intrin.h>

__m64 add(__m64 left, __m64 right) { return _mm_add_pi16(left, right); }

//--- x86intrin-first.c
#include <x86intrin.h>
#include <mmintrin.h>

__m64 multiply(__m64 left, __m64 right) {
  return _mm_mullo_pi16(left, right);
}
