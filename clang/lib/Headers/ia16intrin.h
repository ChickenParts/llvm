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

/* IA-16 follows the conventional 16-bit C data model: unsigned int is only
 * 16 bits, while the architectural EAX/EBX/ECX/EDX, CR4, and MSR-index values
 * exposed by these intrinsics are 32 bits. Keep every public scalar operand
 * that crosses a 32-bit architectural register explicitly unsigned long. */
typedef unsigned long __ia16_u32;

/* Register frames for real-mode firmware and DOS calls. Every field except
 * flags is an input and an output. flags captures the returned FLAGS; its
 * input value is ignored. The compiler preserves the caller's registers,
 * DS, ES and stack, and clears DF after capturing the returned FLAGS.
 * The callee must preserve SS:SP and return normally (IRET for intcall,
 * RETF for farcall). Neither interface changes the caller's interrupt-enable
 * state before entering the callee. Memory effects are unrestricted. The
 * frame pointer must designate a naturally aligned __ia16_regs object.
 */
typedef struct {
  unsigned short ax, bx, cx, dx, si, di, bp, ds, es, flags;
} __ia16_regs;

/* Real-mode interrupt frame and compiler-managed saved registers. These
 * pointers address SS, independently of the interrupted program's DS.
 * The register order is part of the IA16 interrupt ABI, not the intcall ABI.
 */
typedef struct ia16_interrupt_frame {
  unsigned short ip, cs, flags;
} ia16_interrupt_frame_t;
typedef ia16_interrupt_frame_t __attribute__((address_space(2))) *
    ia16_interrupt_frame_ptr_t;

typedef struct ia16_saved_registers {
  unsigned short es, ds, ax, cx, dx, bx, si, di, bp;
} ia16_saved_registers_t;
typedef ia16_saved_registers_t __attribute__((address_space(2))) *
    ia16_saved_registers_ptr_t;
typedef __ia16_regs ia16_regs_t;

/* Valid inside an IA-16 interrupt handler or a saved-register far callback.
 * The pointer is a near offset qualified with address space 2, so every
 * access is relative to SS and the image excludes both the far return address
 * and an interrupt hardware frame. The compiler restores edited registers
 * from this SS-relative image. An interrupt handler returns with IRET; a far
 * callback returns with RETF. IP, CS and FLAGS are separate from this image
 * and are not callback outputs. The callback's editable-register behavior is
 * a foreign far-CALL entry contract; compiler-generated C calls must not keep
 * live values across a callback invocation that edits the corresponding
 * image fields.
 */
#define ia16_interrupt_registers()                                             \
  ((ia16_saved_registers_ptr_t)__builtin_ia16_interrupt_registers())

/* Invoke a saved BIOS vector that returns with IRET. Unlike farcall, flags
 * is input as well as output: the target receives those flags with IF/TF
 * cleared and an interrupt return frame containing their unmasked value.
 * Returned flags are captured in regs; the C caller's IF is preserved and
 * DF is clear on return. The target must preserve SS:SP.
 */
#define ia16_intrchain(address, regs)                                          \
  __builtin_ia16_intrchain((address), (regs))

/* vector must be an integer constant in [0, 255]. address is a packed
 * segment:offset, with the segment in the high 16 bits. */
#define __ia16_intcall(__vector, __regs) \
  __builtin_ia16_intcall((__vector), (__regs))
#define __ia16_farcall(__address, __regs) \
  __builtin_ia16_farcall((__address), (__regs))


typedef union {
  unsigned long long value;
  struct {
    __ia16_u32 low;
    __ia16_u32 high;
  } halves;
} __ia16_u64_parts;

#define __IA16_I486_FN_ATTRS \
  __attribute__((__always_inline__, __nodebug__, __target__("arch=i486")))
#define __IA16_PENTIUM_FN_ATTRS \
  __attribute__((__always_inline__, __nodebug__, __target__("arch=pentium")))

static __inline__ void __IA16_I486_FN_ATTRS
__ia16_cpuid(__ia16_u32 __leaf, __ia16_u32 *__eax, __ia16_u32 *__ebx,
             __ia16_u32 *__ecx, __ia16_u32 *__edx) {
  __ia16_u32 __a, __b, __c, __d;
  __asm__ volatile("movl %4, %%eax\n\t"
                   "xorl %%ecx, %%ecx\n\t"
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
__ia16_cpuid_count(__ia16_u32 __leaf, __ia16_u32 __subleaf,
                   __ia16_u32 *__eax, __ia16_u32 *__ebx,
                   __ia16_u32 *__ecx, __ia16_u32 *__edx) {
  __ia16_u32 __a, __b, __c, __d;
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
__ia16_rdmsr(__ia16_u32 __index) {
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
__ia16_wrmsr(__ia16_u32 __index, unsigned long long __value) {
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

static __inline__ __ia16_u32 __IA16_PENTIUM_FN_ATTRS __ia16_read_cr4(void) {
  __ia16_u32 __value;
  __asm__ volatile("movl %%cr4, %%eax\n\t"
                   "movl %%eax, %0"
                   : "=m"(__value)
                   :
                   : "eax");
  return __value;
}

static __inline__ void __IA16_PENTIUM_FN_ATTRS
__ia16_write_cr4(__ia16_u32 __value) {
  __asm__ volatile("movl %0, %%eax\n\t"
                   "movl %%eax, %%cr4"
                   :
                   : "m"(__value)
                   : "eax", "memory");
}

/* Preserve the scalar wrapper spellings shipped by the original IA-16
 * system-intrinsic header. The underscored names below are the canonical
 * implementation API; these wrappers keep existing source building without
 * weakening the explicit 32-bit C type contract. */
static __inline__ unsigned long long __IA16_PENTIUM_FN_ATTRS
__ia16_readmsr(__ia16_u32 __index) {
  return __ia16_rdmsr(__index);
}

static __inline__ void __IA16_PENTIUM_FN_ATTRS
__ia16_writemsr(__ia16_u32 __index, unsigned long long __value) {
  __ia16_wrmsr(__index, __value);
}

static __inline__ __ia16_u32 __IA16_PENTIUM_FN_ATTRS
__ia16_readcr4(void) {
  return __ia16_read_cr4();
}

static __inline__ void __IA16_PENTIUM_FN_ATTRS
__ia16_writecr4(__ia16_u32 __value) {
  __ia16_write_cr4(__value);
}

/* Familiar Clang/MSVC-style spellings. Because IA-16 int is 16 bits, CPUID
 * output arrays must contain four __ia16_u32 (unsigned long) lanes rather than
 * four unsigned-int lanes. The temporary pointer evaluates the array argument
 * once and deliberately leaves incompatible 16-bit arrays diagnosable. */
#ifndef __cpuid
#define __cpuid(__registers, __leaf)                                         \
  do {                                                                       \
    __ia16_u32 *__ia16_cpuid_registers__ = (__registers);                    \
    __ia16_cpuid((__ia16_u32)(__leaf), &__ia16_cpuid_registers__[0],         \
                   &__ia16_cpuid_registers__[1],                             \
                   &__ia16_cpuid_registers__[2],                             \
                   &__ia16_cpuid_registers__[3]);                            \
  } while (0)
#endif

#ifndef __cpuidex
#define __cpuidex(__registers, __leaf, __subleaf)                            \
  do {                                                                       \
    __ia16_u32 *__ia16_cpuid_registers__ = (__registers);                    \
    __ia16_cpuid_count((__ia16_u32)(__leaf), (__ia16_u32)(__subleaf),        \
                         &__ia16_cpuid_registers__[0],                        \
                         &__ia16_cpuid_registers__[1],                        \
                         &__ia16_cpuid_registers__[2],                        \
                         &__ia16_cpuid_registers__[3]);                       \
  } while (0)
#endif

#ifndef __rdtsc
#define __rdtsc() __ia16_rdtsc()
#endif
#ifndef _rdtsc
#define _rdtsc() __ia16_rdtsc()
#endif
#ifndef __readmsr
#define __readmsr(__index) __ia16_rdmsr((__ia16_u32)(__index))
#endif
#ifndef __writemsr
#define __writemsr(__index, __value)                                         \
  __ia16_wrmsr((__ia16_u32)(__index), (unsigned long long)(__value))
#endif
#ifndef __readcr4
#define __readcr4() __ia16_read_cr4()
#endif
#ifndef __writecr4
#define __writecr4(__value) __ia16_write_cr4((__ia16_u32)(__value))
#endif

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
