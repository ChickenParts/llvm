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

#endif
