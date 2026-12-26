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

/* Add the returned offset to the corresponding chain-table symbol's linked
 * code offset. Vector must be in the range 0 through 255. */
static __inline__ unsigned int
x86_cpl3_interrupt_chain16_offset(unsigned int vector) {
  return vector * 4 + (vector / 32) * 9;
}

static __inline__ unsigned int
x86_cpl3_interrupt_chain32_offset(unsigned int vector) {
  return vector * 4 + (vector / 32) * 11;
}

/* Byte stride of entries in an x86_owned_cpl3_interrupt32_table. */
#define X86_OWNED_CPL3_INTERRUPT32_TABLE_STRIDE 7
#define X86_OWNED_CPL3_INTERRUPT32_TABLE_ENTRIES 256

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

/* The outer-privilege gate uses the same layout, with SS and ESP taken
 * directly from the CPU's five-dword return frame. */
typedef x86_owned_interrupt32_state_t x86_owned_cpl3_interrupt32_state_t;
typedef x86_owned_cpl3_interrupt32_state_t x86_owned_cpl3_exception32_state_t;

/* Dedicated x86_owned_v86_interrupt32(ds, es) and
 * x86_owned_v86_exception32(ds, es) gates use this layout. The six segment
 * fields are real-mode paragraphs from the hardware frame. A gate requires
 * V86 origin on the TSS's 32-bit provider stack. Its C body may edit GPRs
 * and arithmetic flags, and an exception body may edit the low return IP.
 * Segment values, ESP and other flags remain unchanged on IRETD.
 */
typedef x86_owned_interrupt32_state_t x86_owned_v86_interrupt32_state_t;
typedef x86_owned_v86_interrupt32_state_t x86_owned_v86_exception32_state_t;
/* Shared IRQ/exception gate. The handler receives state, a 0/1 hardware
 * error-code presence tag, and the error code (zero for an IRQ). Its third
 * attribute operand is the fixed TSS ESP0 linker symbol address. */
typedef x86_owned_v86_interrupt32_state_t x86_owned_v86_shared32_state_t;
/* Optional diagnostic callback arguments: the raw entry ESP (SS-relative)
 * and one of these saved VM statuses. Unknown means no classified frame
 * exists, and the callback must interpret its own hardware frame. */
#define X86_OWNED_V86_OTHER_VM_CLEAR 0u
#define X86_OWNED_V86_OTHER_VM_UNKNOWN 2u

/* SS:ESP identify the interrupted stack for either saved CS privilege. */
typedef x86_owned_interrupt32_state_t x86_owned_mixed_debug32_state_t;
#define X86_OWNED_DEBUG32_SET_RF 1u
#define X86_OWNED_DEBUG32_CLEAR_TF 2u

/* Mutable exception image for an x86_owned_exception32 entry. The error code
 * is passed as the handler's second unsigned int argument. */
typedef struct x86_owned_exception32_state {
  unsigned int ss, gs, fs, es, ds;
  unsigned int edi, esi, ebp, esp, ebx, edx, ecx, eax;
  unsigned int eip, cs, eflags;
} x86_owned_exception32_state_t;

/* Read-only input image for a nonreturning same-CPL protected far-JMP entry.
 * There is no interrupt or CALL return frame in this record. */
typedef struct __attribute__((packed)) x86_owned_far_jump32_state {
  unsigned int eax, ebx, ecx, edx, esi, edi, ebp, esp;
  unsigned short ds, es, fs, gs, ss, cs;
  unsigned int eflags;
} x86_owned_far_jump32_state_t;

/* Read-only state captured at a returning same-CPL protected far-CALL entry.
 * ESP points at the untouched EIP/CS frame pushed by LCALL. `cs` and `eip`
 * identify the provider entry; `return_eip`, `return_cs`, and `reserved` copy
 * the complete eight-byte caller frame, including its padded CS word. */
typedef struct __attribute__((packed)) x86_owned_far_entry32_state {
  unsigned int eax, ebx, ecx, edx, esi, edi, ebp, esp;
  unsigned short ds, es, fs, gs, ss, cs;
  unsigned int eip, return_eip;
  unsigned short return_cs, reserved;
  unsigned int eflags;
} x86_owned_far_entry32_state_t;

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
__X86_INTERRUPT32_STATIC_ASSERT(sizeof(x86_owned_far_jump32_state_t) == 48,
                                "bad x86 owned far-jump state size");
__X86_INTERRUPT32_STATIC_ASSERT(
    __builtin_offsetof(x86_owned_far_jump32_state_t, eax) == 0 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, ebx) == 4 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, ecx) == 8 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, edx) == 12 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, esi) == 16 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, edi) == 20 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, ebp) == 24 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, esp) == 28 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, ds) == 32 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, es) == 34 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, fs) == 36 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, gs) == 38 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, ss) == 40 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, cs) == 42 &&
        __builtin_offsetof(x86_owned_far_jump32_state_t, eflags) == 44,
    "bad x86 owned far-jump state layout");
__X86_INTERRUPT32_STATIC_ASSERT(sizeof(x86_owned_far_entry32_state_t) == 60,
                                "bad x86 owned far-entry state size");
__X86_INTERRUPT32_STATIC_ASSERT(
    __builtin_offsetof(x86_owned_far_entry32_state_t, eax) == 0 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, ebx) == 4 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, ecx) == 8 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, edx) == 12 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, esi) == 16 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, edi) == 20 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, ebp) == 24 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, esp) == 28 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, ds) == 32 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, es) == 34 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, fs) == 36 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, gs) == 38 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, ss) == 40 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, cs) == 42 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, eip) == 44 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, return_eip) == 48 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, return_cs) == 52 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, reserved) == 54 &&
        __builtin_offsetof(x86_owned_far_entry32_state_t, eflags) == 56,
    "bad x86 owned far-entry state layout");
#undef __X86_INTERRUPT32_STATIC_ASSERT

#endif
