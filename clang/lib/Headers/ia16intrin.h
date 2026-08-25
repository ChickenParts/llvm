/*===---- ia16intrin.h - IA-16 retro X86 intrinsics ----------------------===
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 *===-----------------------------------------------------------------------===
 */

#ifndef __IA16INTRIN_H
#define __IA16INTRIN_H

#if !defined(__ia16__) && !defined(__IA16__)
#error "This header is only meant to be used on the IA-16 target"
#endif

/*
 * IA-16 deliberately keeps ordinary i32 values split across 16-bit general
 * registers.  Pentium system instructions nevertheless read and write the
 * architectural EAX/EBX/ECX/EDX registers.  These wrappers transfer each
 * 32-bit architectural value through memory operands, so using a system
 * intrinsic never makes the allocator invent an ordinary GR32 value.
 */

typedef union {
  unsigned long long value;
  struct {
    unsigned long low;
    unsigned long high;
  } halves;
} __ia16_u64_parts;

#define __IA16_I486_FN_ATTRS                                                  \
  __attribute__((__always_inline__, __nodebug__, __target__("arch=i486")))
#define __IA16_PENTIUM_FN_ATTRS                                               \
  __attribute__((__always_inline__, __nodebug__, __target__("arch=pentium")))

/* Execute CPUID with an explicit subleaf.  The four outputs are 32-bit
 * unsigned long values on IA-16, in EAX/EBX/ECX/EDX order. */
static __inline__ void __IA16_I486_FN_ATTRS
__ia16_cpuid_count(unsigned long __leaf, unsigned long __subleaf,
                   unsigned long __registers[4]) {
  unsigned long __leaf_copy = __leaf;
  unsigned long __subleaf_copy = __subleaf;

  __asm__ volatile("movl %4, %%eax\n\t"
                   "movl %5, %%ecx\n\t"
                   "cpuid\n\t"
                   "movl %%eax, %0\n\t"
                   "movl %%ebx, %1\n\t"
                   "movl %%ecx, %2\n\t"
                   "movl %%edx, %3"
                   : "=m"(__registers[0]), "=m"(__registers[1]),
                     "=m"(__registers[2]), "=m"(__registers[3])
                   : "m"(__leaf_copy), "m"(__subleaf_copy)
                   : "eax", "ebx", "ecx", "edx", "cc", "memory");
}

static __inline__ void __IA16_I486_FN_ATTRS
__ia16_cpuid(unsigned long __leaf, unsigned long __registers[4]) {
  __ia16_cpuid_count(__leaf, 0, __registers);
}

/* Read the Pentium timestamp counter without materializing an i32 SSA value. */
static __inline__ unsigned long long __IA16_PENTIUM_FN_ATTRS
__ia16_rdtsc(void) {
  __ia16_u64_parts __result;

  __asm__ volatile("rdtsc\n\t"
                   "movl %%eax, %0\n\t"
                   "movl %%edx, %1"
                   : "=m"(__result.halves.low),
                     "=m"(__result.halves.high)
                   :
                   : "eax", "edx");
  return __result.value;
}

static __inline__ unsigned long long __IA16_PENTIUM_FN_ATTRS
__ia16_readmsr(unsigned long __register) {
  __ia16_u64_parts __result;
  unsigned long __register_copy = __register;

  __asm__ volatile("movl %2, %%ecx\n\t"
                   "rdmsr\n\t"
                   "movl %%eax, %0\n\t"
                   "movl %%edx, %1"
                   : "=m"(__result.halves.low),
                     "=m"(__result.halves.high)
                   : "m"(__register_copy)
                   : "eax", "ecx", "edx", "memory");
  return __result.value;
}

static __inline__ void __IA16_PENTIUM_FN_ATTRS
__ia16_writemsr(unsigned long __register, unsigned long long __value) {
  __ia16_u64_parts __parts;
  unsigned long __register_copy = __register;
  __parts.value = __value;

  __asm__ volatile("movl %0, %%ecx\n\t"
                   "movl %1, %%eax\n\t"
                   "movl %2, %%edx\n\t"
                   "wrmsr"
                   :
                   : "m"(__register_copy), "m"(__parts.halves.low),
                     "m"(__parts.halves.high)
                   : "eax", "ecx", "edx", "memory");
}

static __inline__ unsigned long __IA16_PENTIUM_FN_ATTRS
__ia16_readcr4(void) {
  unsigned long __value;
  __asm__ volatile("movl %%cr4, %%eax\n\t"
                   "movl %%eax, %0"
                   : "=m"(__value)
                   :
                   : "eax", "memory");
  return __value;
}

static __inline__ void __IA16_PENTIUM_FN_ATTRS
__ia16_writecr4(unsigned long __value) {
  unsigned long __value_copy = __value;
  __asm__ volatile("movl %0, %%eax\n\t"
                   "movl %%eax, %%cr4"
                   :
                   : "m"(__value_copy)
                   : "eax", "memory");
}

/* Familiar MSVC/Clang spellings.  IA-16 callers must use unsigned long for
 * every nominally 32-bit CPUID lane; int is intentionally 16 bits here. */
#ifndef __cpuid
#define __cpuid(__registers, __leaf)                                          \
  __ia16_cpuid((unsigned long)(__leaf), (__registers))
#endif
#ifndef __cpuidex
#define __cpuidex(__registers, __leaf, __subleaf)                             \
  __ia16_cpuid_count((unsigned long)(__leaf),                                 \
                      (unsigned long)(__subleaf), (__registers))
#endif
#ifndef __rdtsc
#define __rdtsc() __ia16_rdtsc()
#endif
#ifndef _rdtsc
#define _rdtsc() __ia16_rdtsc()
#endif
#ifndef __readmsr
#define __readmsr(__register)                                                 \
  __ia16_readmsr((unsigned long)(__register))
#endif
#ifndef __writemsr
#define __writemsr(__register, __value)                                       \
  __ia16_writemsr((unsigned long)(__register),                                \
                   (unsigned long long)(__value))
#endif
#ifndef __readcr4
#define __readcr4() __ia16_readcr4()
#endif
#ifndef __writecr4
#define __writecr4(__value) __ia16_writecr4((unsigned long)(__value))
#endif

#undef __IA16_I486_FN_ATTRS
#undef __IA16_PENTIUM_FN_ATTRS

#endif /* __IA16INTRIN_H */
