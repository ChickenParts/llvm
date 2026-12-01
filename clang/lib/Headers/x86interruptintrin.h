// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __X86INTERRUPTINTRIN_H
#define __X86INTERRUPTINTRIN_H

#if !defined(__i386__)
#error "This header requires 32-bit x86"
#endif

/* Foreground register image for a same-privilege protected-mode INT. */
typedef struct x86_intcall32_regs {
  unsigned int eax, ebx, ecx, edx, esi, edi, ebp, eflags;
} x86_intcall32_regs_t;

#define x86_intcall32(vector, regs) __builtin_x86_intcall32((vector), (regs))

/* Byte stride of entries in an x86_owned_interrupt32_table. */
#define X86_OWNED_INTERRUPT32_TABLE_STRIDE 7

/* This image belongs to the active interrupt handler. The saved ESP slot
 * exists for the hardware save order and must be left alone. */
typedef struct x86_interrupt32_gprs {
  unsigned int edi, esi, ebp, reserved_esp, ebx, edx, ecx, eax;
} x86_interrupt32_gprs_t;

typedef struct x86_interrupt32_frame {
  unsigned int eip, cs, eflags;
} x86_interrupt32_frame_t;

#define x86_interrupt_gprs()                                                   \
  ((x86_interrupt32_gprs_t *)__builtin_x86_interrupt_gprs())

/* Mutable register image owned by an x86_owned_interrupt32 entry. */
typedef struct x86_owned_interrupt32_state {
  unsigned int ss, gs, fs, es, ds;
  unsigned int edi, esi, ebp, esp, ebx, edx, ecx, eax;
  unsigned int eip, cs, eflags;
} x86_owned_interrupt32_state_t;

/* Mutable exception image for an x86_owned_exception32 entry. The error code
 * is passed as the handler's second unsigned int argument. */
typedef struct x86_owned_exception32_state {
  unsigned int ss, gs, fs, es, ds;
  unsigned int edi, esi, ebp, esp, ebx, edx, ecx, eax;
  unsigned int eip, cs, eflags;
} x86_owned_exception32_state_t;

#ifdef __cplusplus
#define __X86_INTERRUPT32_STATIC_ASSERT static_assert
#else
#define __X86_INTERRUPT32_STATIC_ASSERT _Static_assert
#endif
__X86_INTERRUPT32_STATIC_ASSERT(sizeof(x86_owned_interrupt32_state_t) == 64,
                                "bad x86 owned interrupt state size");
__X86_INTERRUPT32_STATIC_ASSERT(
    __builtin_offsetof(x86_owned_interrupt32_state_t, ss) == 0 &&
        __builtin_offsetof(x86_owned_interrupt32_state_t, ds) == 16 &&
        __builtin_offsetof(x86_owned_interrupt32_state_t, edi) == 20 &&
        __builtin_offsetof(x86_owned_interrupt32_state_t, eax) == 48 &&
        __builtin_offsetof(x86_owned_interrupt32_state_t, eip) == 52 &&
        __builtin_offsetof(x86_owned_interrupt32_state_t, eflags) == 60,
    "bad x86 owned interrupt state layout");
__X86_INTERRUPT32_STATIC_ASSERT(sizeof(x86_owned_exception32_state_t) == 64,
                                "bad x86 owned exception state size");
__X86_INTERRUPT32_STATIC_ASSERT(
    __builtin_offsetof(x86_owned_exception32_state_t, ss) == 0 &&
        __builtin_offsetof(x86_owned_exception32_state_t, gs) == 4 &&
        __builtin_offsetof(x86_owned_exception32_state_t, fs) == 8 &&
        __builtin_offsetof(x86_owned_exception32_state_t, es) == 12 &&
        __builtin_offsetof(x86_owned_exception32_state_t, ds) == 16 &&
        __builtin_offsetof(x86_owned_exception32_state_t, edi) == 20 &&
        __builtin_offsetof(x86_owned_exception32_state_t, esi) == 24 &&
        __builtin_offsetof(x86_owned_exception32_state_t, ebp) == 28 &&
        __builtin_offsetof(x86_owned_exception32_state_t, esp) == 32 &&
        __builtin_offsetof(x86_owned_exception32_state_t, ebx) == 36 &&
        __builtin_offsetof(x86_owned_exception32_state_t, edx) == 40 &&
        __builtin_offsetof(x86_owned_exception32_state_t, ecx) == 44 &&
        __builtin_offsetof(x86_owned_exception32_state_t, eax) == 48 &&
        __builtin_offsetof(x86_owned_exception32_state_t, eip) == 52 &&
        __builtin_offsetof(x86_owned_exception32_state_t, cs) == 56 &&
        __builtin_offsetof(x86_owned_exception32_state_t, eflags) == 60,
    "bad x86 owned exception state layout");
#undef __X86_INTERRUPT32_STATIC_ASSERT

#endif
