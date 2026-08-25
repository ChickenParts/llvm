//===--- ia16intrin.h - IA-16 retro x86 scalar intrinsics --------*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef __IA16INTRIN_H
#define __IA16INTRIN_H

#ifndef __ia16__
#error "This header is only supported when targeting IA-16"
#endif

typedef union {
  unsigned long long value;
  struct {
    unsigned long low;
    unsigned long high;
  } halves;
} __ia16_u64_parts;

#define __IA16_I486_FN_ATTRS \
  __attribute__((__always_inline__, __nodebug__, __target__("arch=i486")))
#define __IA16_PENTIUM_FN_ATTRS \
  __attribute__((__always_inline__, __nodebug__, __target__("arch=pentium")))

static __inline__ void __IA16_I486_FN_ATTRS
__ia16_cpuid(unsigned int __leaf, unsigned int *__eax, unsigned int *__ebx,
             unsigned int *__ecx, unsigned int *__edx) {
  unsigned int __a, __b, __c, __d;
  __asm__ volatile("movl %4, %%eax\n\t"
                   "cpuid\n\t"
                   "movl %%eax, %0\n\t"
                   "movl %%ebx, %1\n\t"
                   "movl %%ecx, %2\n\t"
                   "movl %%edx, %3"
                   : "=m"(__a), "=m"(__b), "=m"(__c), "=m"(__d)
                   : "m"(__leaf)
                   : "eax", "ebx", "ecx", "edx", "cc");
  *__eax = __a;
  *__ebx = __b;
  *__ecx = __c;
  *__edx = __d;
}

static __inline__ void __IA16_I486_FN_ATTRS
__ia16_cpuid_count(unsigned int __leaf, unsigned int __subleaf,
                   unsigned int *__eax, unsigned int *__ebx,
                   unsigned int *__ecx, unsigned int *__edx) {
  unsigned int __a, __b, __c, __d;
  __asm__ volatile("movl %4, %%eax\n\t"
                   "movl %5, %%ecx\n\t"
                   "cpuid\n\t"
                   "movl %%eax, %0\n\t"
                   "movl %%ebx, %1\n\t"
                   "movl %%ecx, %2\n\t"
                   "movl %%edx, %3"
                   : "=m"(__a), "=m"(__b), "=m"(__c), "=m"(__d)
                   : "m"(__leaf), "m"(__subleaf)
                   : "eax", "ebx", "ecx", "edx", "cc");
  *__eax = __a;
  *__ebx = __b;
  *__ecx = __c;
  *__edx = __d;
}

static __inline__ unsigned long long __IA16_PENTIUM_FN_ATTRS __ia16_rdtsc(void) {
  __ia16_u64_parts __result;
  __asm__ volatile("rdtsc\n\t"
                   "movl %%eax, %0\n\t"
                   "movl %%edx, %1"
                   : "=m"(__result.halves.low), "=m"(__result.halves.high)
                   :
                   : "eax", "edx");
  return __result.value;
}

static __inline__ unsigned long long __IA16_PENTIUM_FN_ATTRS
__ia16_rdmsr(unsigned int __index) {
  __ia16_u64_parts __result;
  __asm__ volatile("movl %2, %%ecx\n\t"
                   "rdmsr\n\t"
                   "movl %%eax, %0\n\t"
                   "movl %%edx, %1"
                   : "=m"(__result.halves.low), "=m"(__result.halves.high)
                   : "m"(__index)
                   : "eax", "ecx", "edx");
  return __result.value;
}

static __inline__ void __IA16_PENTIUM_FN_ATTRS
__ia16_wrmsr(unsigned int __index, unsigned long long __value) {
  __ia16_u64_parts __input;
  __input.value = __value;
  __asm__ volatile("movl %0, %%ecx\n\t"
                   "movl %1, %%eax\n\t"
                   "movl %2, %%edx\n\t"
                   "wrmsr"
                   :
                   : "m"(__index), "m"(__input.halves.low),
                     "m"(__input.halves.high)
                   : "eax", "ecx", "edx", "memory");
}

static __inline__ unsigned int __IA16_PENTIUM_FN_ATTRS __ia16_read_cr4(void) {
  unsigned int __value;
  __asm__ volatile("movl %%cr4, %%eax\n\t"
                   "movl %%eax, %0"
                   : "=m"(__value)
                   :
                   : "eax");
  return __value;
}

static __inline__ void __IA16_PENTIUM_FN_ATTRS
__ia16_write_cr4(unsigned int __value) {
  __asm__ volatile("movl %0, %%eax\n\t"
                   "movl %%eax, %%cr4"
                   :
                   : "m"(__value)
                   : "eax", "memory");
}

/// Atomically compare the qword at __address with *__expected.  On equality,
/// replace it with __desired and return nonzero.  In either case, store the
/// observed memory value back through __expected.  The caller is responsible
/// for supplying the alignment required by the selected processor and memory
/// system.
///
/// This is an explicit Pentium operation, not a claim that generic IA-16 i64 C
/// atomics are lock-free.  The frontend's generic lock-free width remains 16
/// bits even when this intrinsic is available.
static __inline__ unsigned char __IA16_PENTIUM_FN_ATTRS
__ia16_cmpxchg8b(volatile unsigned long long *__address,
                 unsigned long long *__expected,
                 unsigned long long __desired) {
  __ia16_u64_parts __expected_parts;
  __ia16_u64_parts __desired_parts;
  unsigned char __success;

  __expected_parts.value = *__expected;
  __desired_parts.value = __desired;

  __asm__ volatile("movl %2, %%eax\n\t"
                   "movl %3, %%edx\n\t"
                   "movl %4, %%ebx\n\t"
                   "movl %5, %%ecx\n\t"
                   "lock cmpxchg8b %1\n\t"
                   "sete %0\n\t"
                   "movl %%eax, %2\n\t"
                   "movl %%edx, %3"
                   : "=m"(__success), "+m"(*__address),
                     "+m"(__expected_parts.halves.low),
                     "+m"(__expected_parts.halves.high)
                   : "m"(__desired_parts.halves.low),
                     "m"(__desired_parts.halves.high)
                   : "eax", "ebx", "ecx", "edx", "cc", "memory");

  *__expected = __expected_parts.value;
  return __success;
}

#undef __IA16_PENTIUM_FN_ATTRS
#undef __IA16_I486_FN_ATTRS

#endif
