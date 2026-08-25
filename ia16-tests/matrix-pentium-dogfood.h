#ifndef IA16_MATRIX_PENTIUM_DOGFOOD_H
#define IA16_MATRIX_PENTIUM_DOGFOOD_H

#include <x86intrin.h>

volatile unsigned long long ia16_matrix_tsc_sink;
volatile unsigned long ia16_matrix_cpuid_sink[4];

/*
 * Keep safe, unprivileged Pentium system instructions in every Pentium-class
 * matrix object.  The wrappers bridge EAX/EBX/ECX/EDX through memory, so this
 * also exercises the invariant that ordinary i32 values remain split across
 * 16-bit registers outside the inline-assembly boundary.
 */
__attribute__((noinline, target("arch=pentium"))) void
ia16_matrix_pentium_system_intrinsics(void) {
  unsigned long registers[4];

  __cpuid(registers, 0);
  ia16_matrix_cpuid_sink[0] = registers[0];
  ia16_matrix_cpuid_sink[1] = registers[1];
  ia16_matrix_cpuid_sink[2] = registers[2];
  ia16_matrix_cpuid_sink[3] = registers[3];
  ia16_matrix_tsc_sink = __rdtsc();
}

#endif /* IA16_MATRIX_PENTIUM_DOGFOOD_H */
