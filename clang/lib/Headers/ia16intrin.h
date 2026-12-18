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

/* Byte stride for indexing an i386 x86_owned_interrupt32_table symbol. */
#define X86_OWNED_INTERRUPT32_TABLE_STRIDE 7

/* Byte stride for indexing an i386 x86_owned_cpl3_interrupt32_table symbol. */
#define X86_OWNED_CPL3_INTERRUPT32_TABLE_STRIDE 7
#define X86_OWNED_CPL3_INTERRUPT32_TABLE_ENTRIES 256

/* IA-16 follows the conventional 16-bit C data model: unsigned int is only
 * 16 bits, while the architectural EAX/EBX/ECX/EDX, CR4, and MSR-index values
 * exposed by these intrinsics are 32 bits. Keep every public scalar operand
 * that crosses a 32-bit architectural register explicitly unsigned long. */
typedef unsigned long __ia16_u32;

/* Register frames for real-mode firmware and DOS calls. Every field except
 * flags is an input and an output. flags captures the returned FLAGS; its
 * input value is ignored. On 386+, intcall and intcall_push zero-extend the
 * SI, DI and BP inputs into ESI, EDI and EBP. The compiler preserves the
 * caller's registers,
 * DS, ES and stack, and clears DF after capturing the returned FLAGS.
 * The callee must preserve SS:SP and return normally (IRET for intcall,
 * RETF for farcall). Neither interface changes the caller's interrupt-enable
 * state before entering the callee. Memory effects are unrestricted. The
 * frame pointer must designate a naturally aligned __ia16_regs object.
 */
typedef struct {
  unsigned short ax, bx, cx, dx, si, di, bp, ds, es, flags;
} __ia16_regs;

/* Full-width counterpart for BIOS interfaces which consume or return 386+
 * EAX, EBX, ECX, or EDX. SI/DI/BP and DS/ES remain their real-mode word
 * values. The target's returned FLAGS are captured; the input flags field is
 * ignored, as with __ia16_intcall. */
typedef struct {
  __ia16_u32 eax, ebx, ecx, edx;
  unsigned short si, di, bp, ds, es, flags;
} __ia16_regs32;
typedef __ia16_regs32 ia16_regs32_t;

/* A full register image for reflected real-mode interrupt handlers. FLAGS
 * supplies the synthetic IRET return frame and captures the handler's
 * returned FLAGS. */
typedef struct {
  __ia16_u32 eax, ebx, ecx, edx, esi, edi, ebp;
  unsigned short ds, es, fs, gs, flags;
} ia16_realmode_regs32_t;

/* A dispatched far entry reads the capability byte relative to entry CS.
 * Initialize cpu386 after CPU discovery and leave active_depth to the entry. */
typedef struct {
  unsigned char cpu386;
  unsigned char active_depth;
} ia16_dispatched_far_control_t;

typedef __ia16_regs __attribute__((address_space(2))) *
    ia16_dispatched_far_regs16_ptr_t;
typedef ia16_realmode_regs32_t __attribute__((address_space(2))) *
    ia16_dispatched_far_regs32_ptr_t;

#define IA16_DISPATCHED_FAR_MAX_DEPTH 4

/* A terminal real-mode context on 386 or later. The destination provides
 * 42 writable, non-overlapping bytes below SP, with no offset wrap. The
 * transfer zero-extends ESP and resumes at CS:IP with normalized FLAGS.
 * See IA16ContextTransfer.rst for the stack and interrupt requirements. */
typedef struct {
  ia16_realmode_regs32_t regs;
  unsigned short ip, cs, sp, ss;
} ia16_realmode_context32_t;

#define ia16_realmode_context_transfer32(...)                                  \
  do {                                                                         \
    const ia16_realmode_context32_t __ia16_rm_context__ = (__VA_ARGS__);         \
    __builtin_ia16_realmode_context_transfer32(                                 \
        __ia16_rm_context__.regs.eax, __ia16_rm_context__.regs.ebx,              \
        __ia16_rm_context__.regs.ecx, __ia16_rm_context__.regs.edx,              \
        __ia16_rm_context__.regs.esi, __ia16_rm_context__.regs.edi,              \
        __ia16_rm_context__.regs.ebp, __ia16_rm_context__.regs.ds,               \
        __ia16_rm_context__.regs.es, __ia16_rm_context__.regs.fs,               \
        __ia16_rm_context__.regs.gs, __ia16_rm_context__.ip,                    \
        __ia16_rm_context__.cs, __ia16_rm_context__.regs.flags,                 \
        __ia16_rm_context__.sp, __ia16_rm_context__.ss);                        \
  } while (0)

_Static_assert(sizeof(ia16_realmode_regs32_t) == 38,
               "IA16 reflected full-width image must be 38 bytes");
_Static_assert(__builtin_offsetof(ia16_realmode_regs32_t, eax) == 0 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, ebx) == 4 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, ecx) == 8 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, edx) == 12 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, esi) == 16 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, edi) == 20 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, ebp) == 24 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, ds) == 28 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, es) == 30 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, fs) == 32 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, gs) == 34 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, flags) == 36,
               "bad IA16 reflected full-width image layout");

_Static_assert(sizeof(__ia16_regs32) == 28,
               "IA16 full-width INT frame must contain fourteen words");
_Static_assert(__builtin_offsetof(__ia16_regs32, eax) == 0 &&
                   __builtin_offsetof(__ia16_regs32, ebx) == 4 &&
                   __builtin_offsetof(__ia16_regs32, ecx) == 8 &&
                   __builtin_offsetof(__ia16_regs32, edx) == 12 &&
                   __builtin_offsetof(__ia16_regs32, si) == 16 &&
                   __builtin_offsetof(__ia16_regs32, di) == 18 &&
                   __builtin_offsetof(__ia16_regs32, bp) == 20 &&
                   __builtin_offsetof(__ia16_regs32, ds) == 22 &&
                   __builtin_offsetof(__ia16_regs32, es) == 24 &&
                   __builtin_offsetof(__ia16_regs32, flags) == 26,
               "bad IA16 full-width INT frame layout");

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

/* Extended state for 386+ real-mode interrupt services. The four 32-bit
 * registers retain the compiler interrupt image's low words and add their
 * live upper halves. The remaining words have the same meanings as
 * ia16_saved_registers_t plus the editable hardware FLAGS word. */
typedef struct ia16_interrupt_registers32 {
  unsigned short es, ds;
  __ia16_u32 eax, ecx, edx, ebx;
  unsigned short si, di, bp, flags;
} ia16_interrupt_registers32_t;
typedef ia16_interrupt_registers32_t __attribute__((address_space(2))) *
    ia16_interrupt_registers32_ptr_t;

_Static_assert(sizeof(ia16_interrupt_registers32_t) == 28,
               "IA16 extended interrupt state must contain fourteen words");
_Static_assert(__builtin_offsetof(ia16_interrupt_registers32_t, eax) == 4 &&
                   __builtin_offsetof(ia16_interrupt_registers32_t, ecx) == 8 &&
                   __builtin_offsetof(ia16_interrupt_registers32_t, edx) == 12 &&
                   __builtin_offsetof(ia16_interrupt_registers32_t, ebx) == 16 &&
                   __builtin_offsetof(ia16_interrupt_registers32_t, si) == 20 &&
                   __builtin_offsetof(ia16_interrupt_registers32_t, di) == 22 &&
                   __builtin_offsetof(ia16_interrupt_registers32_t, bp) == 24 &&
                   __builtin_offsetof(ia16_interrupt_registers32_t, flags) == 26,
               "bad IA16 extended interrupt state layout");
typedef __ia16_regs ia16_regs_t;

/* A complete IA-16 context for a non-returning context transfer. The field
 * order is the architectural transfer order and is also the stable source
 * layout used by the compiler builtin. The SS-qualified pointer spelling is
 * provided for code which needs to keep a context in the near stack segment;
 * ia16_context_transfer() accepts the value so that the frontend can first
 * copy it into a private SS record before changing SS:SP. */
typedef struct ia16_context {
  unsigned short ax, bx, cx, dx, si, di, bp;
  unsigned short ds, es, ss, sp, cs, ip, flags;
} ia16_context_t;
typedef ia16_context_t __attribute__((address_space(2))) *
    ia16_context_ss_ptr_t;

/* Same-privilege 386 context. Segment selectors and the supplied stack must
 * satisfy the protected-mode transfer contract in IA16ContextTransfer.rst. */
typedef struct ia16_context32 {
  unsigned long eax, ebx, ecx, edx, esi, edi, ebp;
  unsigned short ds, es, fs, gs;
  unsigned long eip;
  unsigned short cs;
  unsigned long eflags, esp;
  unsigned short ss;
} ia16_context32_t;

/* Read-only state captured at a foreign 386+ real-mode CALL FAR boundary.
 * The snapshot lives on the compiler-owned entry stack. return_ip and
 * return_cs describe the original far-return frame still present in the
 * caller's stack segment. */
typedef struct __attribute__((packed)) ia16_far_entry32_state {
  unsigned long eax, ebx, ecx, edx, esi, edi, ebp, esp;
  unsigned short ds, es, fs, gs, ss, cs, ip, return_ip, return_cs, flags;
} ia16_far_entry32_state_t;
typedef const ia16_far_entry32_state_t __attribute__((address_space(2))) *
    ia16_far_entry32_state_ptr_t;

/* Read-only input image for a nonreturning real-mode far-JMP entry. Unlike
 * ia16_far_entry32_state_t, this has no CALL return words or entry IP field. */
typedef struct __attribute__((packed)) ia16_far_jump_entry32_state {
  unsigned long eax, ebx, ecx, edx, esi, edi, ebp, esp;
  unsigned short ds, es, fs, gs, ss, cs;
  unsigned long eflags;
} ia16_far_jump_entry32_state_t;
typedef const ia16_far_jump_entry32_state_t
    __attribute__((address_space(2))) *ia16_far_jump_entry32_state_ptr_t;

_Static_assert(sizeof(ia16_far_jump_entry32_state_t) == 48,
               "bad IA16 far-jump entry state size");
_Static_assert(__builtin_offsetof(ia16_far_jump_entry32_state_t, eax) == 0 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, ebx) == 4 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, ecx) == 8 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, edx) == 12 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, esi) == 16 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, edi) == 20 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, ebp) == 24 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, esp) == 28 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, ds) == 32 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, es) == 34 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, fs) == 36 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, gs) == 38 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, ss) == 40 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, cs) == 42 &&
                   __builtin_offsetof(ia16_far_jump_entry32_state_t, eflags) == 44,
               "bad IA16 far-jump entry state layout");

_Static_assert(sizeof(ia16_far_entry32_state_t) == 52,
               "IA16 foreign far-entry state must be 52 bytes");
_Static_assert(__builtin_offsetof(ia16_far_entry32_state_t, eax) == 0 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ebx) == 4 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ecx) == 8 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, edx) == 12 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, esi) == 16 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, edi) == 20 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ebp) == 24 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, esp) == 28 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ds) == 32 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, es) == 34 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, fs) == 36 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, gs) == 38 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ss) == 40 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, cs) == 42 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, ip) == 44 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, return_ip) ==
                       46 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, return_cs) ==
                       48 &&
                   __builtin_offsetof(ia16_far_entry32_state_t, flags) == 50,
               "bad IA16 foreign far-entry state layout");

#define ia16_context_transfer32(...)                                           \
  do {                                                                         \
    const ia16_context32_t __ia16_context32_value__ = (__VA_ARGS__);           \
    __builtin_x86_context_transfer32(                                          \
        __ia16_context32_value__.eax, __ia16_context32_value__.ebx,            \
        __ia16_context32_value__.ecx, __ia16_context32_value__.edx,            \
        __ia16_context32_value__.esi, __ia16_context32_value__.edi,            \
        __ia16_context32_value__.ebp, __ia16_context32_value__.ds,             \
        __ia16_context32_value__.es, __ia16_context32_value__.fs,              \
        __ia16_context32_value__.gs, __ia16_context32_value__.eip,             \
        __ia16_context32_value__.cs, __ia16_context32_value__.eflags,          \
        __ia16_context32_value__.esp, __ia16_context32_value__.ss);            \
  } while (0)

/* Raw entry contracts use this stable by-value snapshot spelling. The
 * segment constants also identify CS-derived segments for frame-free
 * far-JMP entries; the remaining values are ia16_raw_entry() policies. */
typedef ia16_context_t ia16_entry_snapshot_t;
enum {
  IA16_ENTRY_SEGMENT_CS = 1,
  IA16_ENTRY_SEGMENT_ZERO = 2,
  IA16_ENTRY_CLEAR_DF = 1,
  IA16_ENTRY_ENABLE_IF_AFTER_SETUP = 1,
  IA16_ENTRY_NO_CAPTURE = 0,
  IA16_ENTRY_CAPTURE_INCOMING = 1,
};

_Static_assert(sizeof(ia16_context_t) == 28,
               "IA16 context must contain fourteen 16-bit words");
_Static_assert(__builtin_offsetof(ia16_context_t, ax) == 0,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, bx) == 2,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, cx) == 4,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, dx) == 6,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, si) == 8,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, di) == 10,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, bp) == 12,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, ds) == 14,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, es) == 16,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, ss) == 18,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, sp) == 20,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, cs) == 22,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, ip) == 24,
               "bad IA16 context layout");
_Static_assert(__builtin_offsetof(ia16_context_t, flags) == 26,
               "bad IA16 context layout");

/* FLAGS bits accepted by ia16_context_transfer(). On an 8086, bits 1 and
 * 12..15 read as one and bits 3 and 5 are reserved. Later processors assign
 * control meaning to some of bits 12..15 (IOPL and NT), so the compiler
 * clears them in the frame. It preserves writable bits and sets bit 1.
 * IA16_FLAGS_8086_FIXED_ONES describes 8086 readback only; use
 * IA16_FLAGS_DEFAULT for a transfer with no writable flags set. */
#define IA16_FLAGS_CF 0x0001u
#define IA16_FLAGS_BIT1 0x0002u
#define IA16_FLAGS_PF 0x0004u
#define IA16_FLAGS_AF 0x0010u
#define IA16_FLAGS_ZF 0x0040u
#define IA16_FLAGS_SF 0x0080u
#define IA16_FLAGS_TF 0x0100u
#define IA16_FLAGS_IF 0x0200u
#define IA16_FLAGS_DF 0x0400u
#define IA16_FLAGS_OF 0x0800u
#define IA16_FLAGS_8086_WRITABLE_MASK 0x0fd5u
#define IA16_FLAGS_8086_FIXED_ONES 0xf002u
#define IA16_FLAGS_8086_RESERVED 0x0028u
#define IA16_FLAGS_DEFAULT IA16_FLAGS_BIT1

/* The all-fields constant test permits harmless repeated use of a constant
 * compound literal at -O0. Otherwise, snapshot the source exactly once in a
 * private const value before passing its fields to the generic builtin. The
 * variadic form is required for compound literals whose initializer contains
 * commas. */
#define ia16_context_transfer(...)                                             \
  do {                                                                         \
    if (__builtin_constant_p((__VA_ARGS__).ax) &&                              \
        __builtin_constant_p((__VA_ARGS__).bx) &&                              \
        __builtin_constant_p((__VA_ARGS__).cx) &&                              \
        __builtin_constant_p((__VA_ARGS__).dx) &&                              \
        __builtin_constant_p((__VA_ARGS__).si) &&                              \
        __builtin_constant_p((__VA_ARGS__).di) &&                              \
        __builtin_constant_p((__VA_ARGS__).bp) &&                              \
        __builtin_constant_p((__VA_ARGS__).ds) &&                              \
        __builtin_constant_p((__VA_ARGS__).es) &&                              \
        __builtin_constant_p((__VA_ARGS__).ss) &&                              \
        __builtin_constant_p((__VA_ARGS__).sp) &&                              \
        __builtin_constant_p((__VA_ARGS__).cs) &&                              \
        __builtin_constant_p((__VA_ARGS__).ip) &&                              \
        __builtin_constant_p((__VA_ARGS__).flags)) {                           \
      __builtin_ia16_context_transfer(                                         \
          (__VA_ARGS__).ax, (__VA_ARGS__).bx, (__VA_ARGS__).cx,                \
          (__VA_ARGS__).dx, (__VA_ARGS__).si, (__VA_ARGS__).di,                \
          (__VA_ARGS__).bp, (__VA_ARGS__).ds, (__VA_ARGS__).es,                \
          (__VA_ARGS__).ss, (__VA_ARGS__).sp, (__VA_ARGS__).cs,                \
          (__VA_ARGS__).ip, (__VA_ARGS__).flags);                              \
    } else {                                                                   \
      const ia16_context_t __ia16_context_value__ = (__VA_ARGS__);             \
      __builtin_ia16_context_transfer(                                         \
          __ia16_context_value__.ax, __ia16_context_value__.bx,                \
          __ia16_context_value__.cx, __ia16_context_value__.dx,                \
          __ia16_context_value__.si, __ia16_context_value__.di,                \
          __ia16_context_value__.bp, __ia16_context_value__.ds,                \
          __ia16_context_value__.es, __ia16_context_value__.ss,                \
          __ia16_context_value__.sp, __ia16_context_value__.cs,                \
          __ia16_context_value__.ip, __ia16_context_value__.flags);            \
    }                                                                          \
  } while (0)

/* Valid inside an IA-16 interrupt handler or a saved-register far callback.
 * The pointer is a near offset qualified with address space 2, so every
 * access is relative to SS and the image excludes both the far return address
 * and an interrupt hardware frame. The compiler restores edited registers
 * from this SS-relative image. An interrupt handler returns with IRET; a far
 * callback returns with RETF. IP, CS and FLAGS are separate from this image
 * and are not callback outputs. The callback's editable-register behavior is
 * a foreign far-CALL entry contract; its distinct function type diagnoses
 * compiler-generated direct and indirect C calls.
 */
#define ia16_interrupt_registers()                                             \
  ((ia16_saved_registers_ptr_t)__builtin_ia16_interrupt_registers())

/* Private-stack interrupt only: interrupted SS in the high word and the SP
 * of the incoming hardware IP/CS/FLAGS frame in the low word. */
#define ia16_interrupted_stack() __builtin_ia16_interrupted_stack()

/* Invoke a saved BIOS vector that returns with IRET. Unlike farcall, flags
 * is input as well as output: the target receives those flags with IF/TF
 * cleared and an interrupt return frame containing their unmasked value.
 * Returned flags are captured in regs; the C caller's IF is preserved and
 * DF is clear on return. The target must preserve SS:SP.
 */
#define ia16_intrchain(address, regs)                                          \
  __builtin_ia16_intrchain((address), (regs))

/* Define an empty [[clang::ia16_irq_table(count, handler)]] function, then
 * install the indexed entries at IVT vectors of your choice. The table and
 * near C handler must share a code segment. The handler receives the slot
 * index, then the editable SS-relative GPR and hardware frames. It starts
 * with IF/TF and DF clear, with DS set to entry CS or to the optional
 * linker-supplied segment in the third attribute argument. Do not assume
 * SS equals DS. The wrapper restores the image and returns with IRET.
 */
#define IA16_IRQ_TABLE_STRIDE 3u
#define ia16_irq_table_entry(segment, table, slot)                             \
  __builtin_ia16_mkfp((segment),                                               \
                      (unsigned short)(table) + IA16_IRQ_TABLE_STRIDE * (slot))

/* Invoke a real-mode IRQ handler at a packed far target on [segment:top].
 * interrupted points to the input register image on the current SS. flags
 * supplies arithmetic FLAGS and DF. Both the target's live FLAGS and its IRET
 * frame have IF/TF clear. Outputs are discarded. The handler must IRET
 * without changing SS:SP or setting IF/TF in that frame. Reserve 18 writable
 * bytes below top plus the handler's stack usage, disjoint from the current
 * stack and without wrap. Each nested call needs a separate stack extent.
 * Call with DF and TF clear. The switch masks IRQs until IRET has returned
 * to the C stack. NMI stack ownership is the caller's responsibility.
 */
#define ia16_chain_irq_on_stack(target, segment, top, interrupted, flags)      \
  __builtin_ia16_chain_irq_on_stack(                                           \
      (target), (segment), (top),                                             \
      (interrupted), (flags))

/* A service helper runs only on a 386+ branch. Its dedicated calling
 * convention snapshots full EAX/EBX/ECX/EDX at the function boundary, fills
 * the state with the compiler's saved low words and hardware FLAGS, and
 * commits edits on every return. The entry/dispatcher remains at its 8086
 * target. Apply the attribute to a direct-call-only helper targeted to 386+
 * and declare it with these three SS-qualified pointers.
 */
/* Full-width saved-vector call for an IA16 interrupt service helper. It uses
 * and updates all fields of ia16_interrupt_registers32_t. The target receives
 * FLAGS with IF and TF cleared and an IRET frame containing the supplied
 * FLAGS; its returned GPRs, segments and FLAGS are copied back. The helper's
 * caller registers and IF are preserved, and DF is clear on return. The target
 * must preserve SS:SP and return with IRET.
 */
#define ia16_intrchain32(address, regs)                                        \
  __builtin_ia16_intrchain32((address), (regs))

/* Reflect an interrupt handler at a runtime packed far address onto the
 * caller-supplied real-mode SS:SP. target must be a valid non-null packed
 * far address. Copy count words from words to begin at SP.
 * regs supplies the initial GPR and DS/ES/FS/GS image; its flags field seeds
 * the synthetic return frame. The compiler places the 36-byte register image
 * and two IRET frames immediately below SP. The 48-byte bootstrap and count
 * words must fit in the 64KB stack-offset ring. The target enters with IF and
 * TF clear and must return through its IRET frame without changing SS:SP. Its
 * GPRs, DS/ES/FS/GS, and returned FLAGS are copied to regs. The caller's
 * registers, SS:SP, and IF are restored; DF is clear on return. Pointers may be
 * far in any data model.
 */
#define __ia16_intrchain32_on_stack(target, segment, sp, words, count, regs)    \
  __builtin_ia16_intrchain32_on_stack(                                         \
      (target), (segment), (sp),                                               \
      (unsigned long)(const unsigned short                                       \
                          __attribute__((address_space(3))) *)(words),        \
      (count),                                                                 \
      (unsigned long)(ia16_realmode_regs32_t                                   \
                          __attribute__((address_space(3))) *)(regs))

/* Call a runtime packed real-mode far procedure on the supplied SS:SP.
 * The words are copied in ascending order to SS:[SP+2*i]. A 386+ IRET entry
 * frame below SP sets arithmetic flags and DF from regs->flags, forces bit 1,
 * and clears IF/TF. The procedure sees only its two-word RETF frame at
 * SS:[SP-4] (IP) and SS:[SP-2] (CS); its first argument is at callee SP+4.
 * The RETF continuation captures live FLAGS before any cleanup instruction.
 * The compiler uses 46 bytes below SP for register and entry state; the
 * argument image and scratch must fit without wrapping or overlap in the
 * 64KB SS offset ring. The procedure must RETF and leave SS:SP unchanged.
 * Its GPRs, DS/ES/FS/GS, and live returned FLAGS are copied to regs. The
 * monitor's registers, segments, SS:SP, and IF are restored, and DF is clear
 * on return. Keep the executable monitor stack resident until this call
 * returns; interrupt/NMI behavior remains the caller's responsibility.
 * A null words pointer is valid when count is zero. Pointers may be far in
 * any data model.
 */
#define __ia16_farcall32_on_stack(target, segment, sp, words, count, regs)     \
  __builtin_ia16_farcall32_on_stack(                                          \
      (target), (segment), (sp),                                               \
      (unsigned long)(const unsigned short                                       \
                          __attribute__((address_space(3))) *)(words),        \
      (count),                                                                 \
      (unsigned long)(ia16_realmode_regs32_t                                   \
                          __attribute__((address_space(3))) *)(regs))

/* Call a same-CPL, 16-bit protected-mode far procedure on the supplied
 * SS:ESP. The argument count must be a compile-time constant in [0, 32739].
 * The words are copied in ascending order to SS:[ESP + 2*i]. The operation
 * reserves 46 bytes below ESP: 36 bytes of GPR/selector state, a six-byte
 * hidden IRET frame (whose FLAGS word comes from regs->flags), and a four-byte
 * RETF frame. The procedure sees only its two-word RETF frame at ESP-4; its
 * first argument is at entry ESP+4. Twelve metadata bytes follow the arguments:
 * monitor ESP (dword), monitor SS (word), monitor record offset (word), and
 * the packed far pointer to regs (dword). The fixed argument count lets the
 * return landing pad find this metadata through SS even if DS/ES/FS/GS change.
 * The compiler enters with IF/TF clear, captures returned FLAGS before
 * cleanup, and restores the caller's exact SS:ESP and selectors. IF is restored
 * from the caller; DF is cleared on return for the IA16 C ABI.
 *
 * Caller and target must run at CPL0; CLI protects the transition. The caller
 * must have TF clear, and the target must not enable interrupts or single-step
 * during the call. The supplied selector must be a present writable stack
 * selector at CPL0; the target must be a present 16-bit code selector at CPL0,
 * must RETF without stack cleanup, and must preserve SS:ESP. B=0 stacks use
 * the low SP for memory accesses while preserving the full ESP
 * value. B=1 stacks use full ESP for stack instructions; ordinary IA16 C code
 * still uses 16-bit BP-relative argument/local accesses, so its accessed
 * stack window must fit in the low 64KB. The arguments, metadata, and 46-byte
 * bootstrap must fit in the selector limit without wrapping. Source words,
 * target stack, output register object, monitor record, and saved monitor
 * frame must be physically disjoint; source and output far-pointer ranges
 * must remain inside their selectors without wrapping. The monitor
 * code and stack must remain resident until return. The operation is
 * synchronous, masks IRQs during transitions, and does not support asynchronous
 * reentry or NMI entry. A null words pointer is valid when count is zero.
 */
#define __ia16_farcall32_on_pm_stack(target, segment, esp, words, count, regs)  \
  __builtin_ia16_farcall32_on_pm_stack(                                       \
      (target), (segment), (esp),                                             \
      (unsigned long)(const unsigned short                                       \
                          __attribute__((address_space(3))) *)(words),        \
      (count),                                                                 \
      (unsigned long)(ia16_realmode_regs32_t                                   \
                          __attribute__((address_space(3))) *)(regs))

/* Terminal saved-vector chain, only in an IA16 private-stack interrupt.
 * address is evaluated once and names a valid, non-null packed segment:offset.
 * Restore edited registers and the original hardware-frame address, then JMP
 * far to the old handler; it returns directly to the interrupted caller via
 * IRET. Live FLAGS come from entry, with IF and TF disabled. The old
 * handler must preserve SS:SP. This operation never resumes the C handler.
 */
#define __ia16_iret_tailchain(address) \
  __builtin_ia16_iret_tailchain((address))

/* vector must be an integer constant in [0, 255]. address is a packed
 * segment:offset, with the segment in the high 16 bits. */
#define __ia16_intcall(__vector, __regs) \
  __builtin_ia16_intcall((__vector), (__regs))

/* Register-frame interrupt call with one caller-stack word immediately below
 * the interrupt frame. On handler entry, the supplied word is at SS:SP+6,
 * following the native IP, CS and FLAGS words. The compiler captures returned
 * FLAGS before discarding the word, restores the caller's SS:SP, segments, and
 * compiler-visible registers, and copies the usual ia16_regs_t outputs back.
 * The word is staged in SS and pushed immediately before INT, so this works
 * with 8086 PUSH encodings and independently of the near-data segment. */
#define __ia16_intcall_push(__vector, __word, __regs) \
  __builtin_ia16_intcall_push((__vector), (__word), (__regs))

/* Compact interrupt call for services whose only defined input and output is
 * AX. __vector must be an integer constant in [0, 255]. Other registers are
 * unspecified to the handler and may be clobbered. The compiler models the
 * other GPR and memory effects; BP, DS, ES, and SS:SP are preserved. DF is
 * cleared before returning to C. IF follows the BIOS's IRET flags. The target
 * must preserve SS:SP and return with IRET. */
#define __ia16_intcall_ax(__vector, __ax) \
  __builtin_ia16_intcall_ax((__vector), (__ax))

/* Compact interrupt call for services whose only defined input is AX and
 * whose returned AX and FLAGS are both needed. The result is a 32-bit value
 * with returned FLAGS in bits 31:16 and returned AX in bits 15:0. Other
 * registers are unspecified to the handler and may be clobbered. Use this only
 * when the service contract does not consume those inputs: zero fields in an
 * ia16_regs_t passed to __ia16_intcall are still real register inputs. The
 * compiler models the other GPR and memory effects; BP, DS, ES, and SS:SP are
 * preserved. FLAGS is captured before DF is cleared for C. IF follows the
 * BIOS's IRET flags. The target must preserve SS:SP and return with IRET. */
#define __ia16_intcall_ax_flags(__vector, __ax) \
  __builtin_ia16_intcall_ax_flags((__vector), (__ax))

/* Published before a foreign-stack INT, so nested kernel entries can start
 * below the suspended compiler frame. This is output only, not a recovery
 * cookie; abandoning the invocation requires no compiler cleanup. */
typedef struct ia16_suspended_stack {
  unsigned short ss, sp;
} ia16_suspended_stack_t;

/* Real-mode INT on exactly segment:sp. Copy image_words ascending words to
 * segment:sp before INT, install regs (including normalized input FLAGS), and
 * copy all returned registers/FLAGS out after restoring C's SS:SP and IF.
 * No private words occur between the native interrupt frame and image.
 * suspended may be null. The compiler uses a per-call executable RAM-stack
 * trampoline; preserve that suspended frame until the handler returns or
 * abandons the invocation. See IA16Interrupts.md for memory/stack ownership.
 * Explicit SS-qualified pointers can be passed when C's DS differs from SS. */
#define __ia16_intcall_on_stack(__vector, __segment, __sp, __image, __words,     \
                                __regs, __suspended)                           \
  __builtin_ia16_intcall_on_stack(                                             \
      (__vector), (__segment), (__sp),                                        \
      (unsigned long)(const void __attribute__((address_space(3))) *)(__image), \
      (__words),                                                             \
      (unsigned long)(void __attribute__((address_space(3))) *)(__regs),        \
      (unsigned long)(void __attribute__((address_space(3))) *)(__suspended))
/* Register-frame INT returning only AX. The complete register image is read
 * as input, while all other results remain local to the compiler trampoline.
 * Stack switching, FLAGS handling, publication, and the suspended-frame
 * contract match __ia16_intcall_on_stack. */
#define __ia16_intcall_on_stack_ax(__vector, __segment, __sp, __image, __words, \
                                   __regs, __suspended)                        \
  __builtin_ia16_intcall_on_stack_ax(                                          \
      (__vector), (__segment), (__sp),                                        \
      (unsigned long)(const void __attribute__((address_space(3))) *)(__image), \
      (__words),                                                             \
      (unsigned long)(const void __attribute__((address_space(3))) *)(__regs),  \
      (unsigned long)(void __attribute__((address_space(3))) *)(__suspended))
/* 386+ form of the register-frame interrupt call. This is an ordinary C
 * operation, but its containing function must be targeted to 80386 or later.
 * All four 32-bit GPRs and the 16-bit SI/DI/BP/DS/ES fields are inputs and
 * outputs. SI, DI and BP are zero-extended into ESI, EDI and EBP on entry.
 * flags captures the FLAGS value returned by the BIOS and its input
 * value is ignored. Compiler-visible GPRs, DS, ES, and SS:SP are preserved;
 * DF is cleared before returning to C. As for __ia16_intcall, the caller's IF
 * state follows the BIOS's IRET flags. The BIOS must preserve SS:SP and return
 * with IRET. Memory effects are unrestricted.
 */
#define __ia16_intcall32(__vector, __regs) \
  __builtin_ia16_intcall32((__vector), (__regs))
/* Full ia16_realmode_regs32_t image, including ESI, EDI, EBP, FS and GS.
 * The foreground FLAGS policy is the same as __ia16_intcall32. */
#define __ia16_intcall32_full(__vector, __regs) \
  __builtin_ia16_intcall32_full((__vector), (__regs))
/* Compact foreground INT call for services whose only defined inputs are AX
 * and BX and whose returned register state is not needed. __vector must be an
 * integer constant in [0, 255]. Registers other than AX and BX have
 * unspecified values on entry to the BIOS; returned GPRs and FLAGS are not
 * captured. On 8086, AX/BX/CX/DX/SI/DI are compiler-visible clobbers, so the
 * compiler preserves C values that remain live and the function's C ABI
 * callee-saved registers. BP, DS, ES, and SS:SP are physically preserved by
 * the intrinsic. On 386+, the existing full-width save path also preserves
 * all GPRs, including high halves. DF is cleared on return. IF follows the
 * BIOS's hardware IRET; returned FLAGS are not exposed as C outputs. The
 * target must preserve SS:SP. Memory effects are unrestricted.
 */
#define __ia16_intcall_axbx(__vector, __ax, __bx)                             \
  __builtin_ia16_intcall_axbx((__vector), (__ax), (__bx))
#define __ia16_farcall(__address, __regs) \
  __builtin_ia16_farcall((__address), (__regs))


/* A far __watcall function taking and returning one word.  The word may be a
 * handle or an offset into data whose segment the callback already knows. */
typedef unsigned short __ia16_stack_function_t(unsigned short)
    __attribute__((__watcall__, address_space(6)));

/* Call on [bottom, top) in segment, preserving the caller's SS:SP and FLAGS.
 * Stack storage and near-data DS must satisfy the contract in IA16Interrupts.md.
 * The far function receives context in AX and returns its result in AX. */
static __inline__ __attribute__((__always_inline__, __nodebug__)) unsigned short
__ia16_call_on_stack(unsigned short __segment, unsigned short __bottom,
                     unsigned short __top, __ia16_stack_function_t *__target,
                     unsigned short __context) {
  union {
    __ia16_stack_function_t *function;
    unsigned short word[2];
  } __ia16_target_words;
  __ia16_target_words.function = __target;
  return __builtin_ia16_call_on_stack(__segment, __bottom, __top,
                                      __ia16_target_words.word[0],
                                      __ia16_target_words.word[1],
                                      __context);
}

#define __IA16_I486_FN_ATTRS \
  __attribute__((__always_inline__, __nodebug__, __target__("arch=i486")))
#define __IA16_PENTIUM_FN_ATTRS \
  __attribute__((__always_inline__, __nodebug__, __target__("arch=pentium")))
#define __IA16_FLAGS_FN_ATTRS \
  __attribute__((__always_inline__, __nodebug__))
#define __IA16_EFLAGS_FN_ATTRS \
  __attribute__((__always_inline__, __nodebug__, __target__("arch=i386")))

/* Six-byte 386 GDTR/IDTR image; base is a linear address. */
typedef struct __attribute__((__packed__)) {
  unsigned short limit;
  __ia16_u32 base;
} ia16_descriptor_table_t;
typedef struct { unsigned short cs, ds, es, ss; } ia16_mode_segments_t;

// Live segment register selection for the 386+ segment memory builtins.
enum {
  __IA16_SEG_DS,
  __IA16_SEG_ES,
  __IA16_SEG_FS,
  __IA16_SEG_GS,
  __IA16_SEG_SS,
};

#if defined(__TINY__) || defined(__SMALL__)
static __inline__ void __IA16_EFLAGS_FN_ATTRS
__ia16_sgdt(ia16_descriptor_table_t *__p) { __builtin_ia16_sgdt(__p); }
static __inline__ void __IA16_EFLAGS_FN_ATTRS
__ia16_sidt(ia16_descriptor_table_t *__p) { __builtin_ia16_sidt(__p); }
static __inline__ void __IA16_EFLAGS_FN_ATTRS
__ia16_lgdt(const ia16_descriptor_table_t *__p) { __builtin_ia16_lgdt((void *)__p); }
static __inline__ void __IA16_EFLAGS_FN_ATTRS
__ia16_lidt(const ia16_descriptor_table_t *__p) { __builtin_ia16_lidt((void *)__p); }
static __inline__ __ia16_u32 __IA16_EFLAGS_FN_ATTRS
__ia16_read_cr0(void) { return __builtin_ia16_read_cr0(); }
static __inline__ unsigned short __IA16_EFLAGS_FN_ATTRS
__ia16_read_stack_pointer(void) { return __builtin_ia16_read_sp(); }
static __inline__ ia16_mode_segments_t __IA16_EFLAGS_FN_ATTRS
__ia16_read_mode_segments(void) {
  ia16_mode_segments_t __s = {__builtin_ia16_read_cs(), __builtin_ia16_read_ds(),
                              __builtin_ia16_read_es(), __builtin_ia16_read_ss()};
  return __s;
}
/* Preconditions for both operations are specified in IA16ModeSwitch.rst. */
static __inline__ void __IA16_EFLAGS_FN_ATTRS
__ia16_enter_protected_mode(ia16_mode_segments_t __s) {
  __builtin_ia16_mode_switch(__s.cs, __s.ds, __s.es, __s.ss, 1);
}
static __inline__ void __IA16_EFLAGS_FN_ATTRS
__ia16_leave_protected_mode(ia16_mode_segments_t __s) {
  __builtin_ia16_mode_switch(__s.cs, __s.ds, __s.es, __s.ss, 0);
}
#else
/* Keep the header usable for other IA-16 APIs in far-code/data models. */
#define __IA16_MODE_UNAVAILABLE                                               \
  __attribute__((__unavailable__("requires the tiny or small memory model")))
void __ia16_sgdt(ia16_descriptor_table_t *) __IA16_MODE_UNAVAILABLE;
void __ia16_sidt(ia16_descriptor_table_t *) __IA16_MODE_UNAVAILABLE;
void __ia16_lgdt(const ia16_descriptor_table_t *) __IA16_MODE_UNAVAILABLE;
void __ia16_lidt(const ia16_descriptor_table_t *) __IA16_MODE_UNAVAILABLE;
__ia16_u32 __ia16_read_cr0(void) __IA16_MODE_UNAVAILABLE;
unsigned short __ia16_read_stack_pointer(void) __IA16_MODE_UNAVAILABLE;
ia16_mode_segments_t __ia16_read_mode_segments(void) __IA16_MODE_UNAVAILABLE;
void __ia16_enter_protected_mode(ia16_mode_segments_t) __IA16_MODE_UNAVAILABLE;
void __ia16_leave_protected_mode(ia16_mode_segments_t) __IA16_MODE_UNAVAILABLE;
#undef __IA16_MODE_UNAVAILABLE
#endif

/* Read CR0[15:0] with SMSW on 286 or later. Keep the builtin at the call
 * site so that the effective CPU of the calling function is checked. */
#define __ia16_read_msw() __builtin_ia16_read_msw()

/* Copy through protected-mode selectors and 32-bit offsets. The caller
 * supplies a nonzero backward argument for a high-to-low copy. Preconditions
 * are specified in IA16ModeSwitch.rst. */
#define __ia16_pm_memmove32(dst_sel, dst_offset, src_sel, src_offset, count,     \
                            backward)                                         \
  __builtin_ia16_pm_memmove32((dst_sel), (dst_offset), (src_sel), (src_offset),  \
                             (count), (backward))

/* Return and replace the raw 16-bit FLAGS image. These operations do not
 * normalize reserved bits or check whether a requested bit is writable. */
static __inline__ unsigned short __IA16_FLAGS_FN_ATTRS
__ia16_read_flags(void) {
  return __builtin_ia16_read_flags();
}

static __inline__ void __IA16_FLAGS_FN_ATTRS
__ia16_write_flags(unsigned short __flags) {
  __builtin_ia16_write_flags(__flags);
}

/* The 32-bit forms require an i386-or-later function target. Compiler
 * intrinsics bridge their register images through SS-relative memory so the
 * 16-bit register allocator never has to allocate an arbitrary 32-bit
 * general-purpose register. */
static __inline__ __ia16_u32 __IA16_EFLAGS_FN_ATTRS
__ia16_read_eflags(void) {
  return __builtin_ia16_read_eflags();
}

static __inline__ void __IA16_EFLAGS_FN_ATTRS
__ia16_write_eflags(__ia16_u32 __flags) {
  __builtin_ia16_write_eflags(__flags);
}

/* Access the protected-mode task selector without imposing a data-pointer
 * address-space requirement. The selector itself is always a 16-bit word. */
static __inline__ void __IA16_EFLAGS_FN_ATTRS
__ia16_lldt(unsigned short __selector) {
  __builtin_ia16_lldt(__selector);
}

static __inline__ unsigned short __IA16_EFLAGS_FN_ATTRS
__ia16_sldt(void) {
  return __builtin_ia16_sldt();
}

static __inline__ void __IA16_I486_FN_ATTRS
__ia16_cpuid(__ia16_u32 __leaf, __ia16_u32 *__eax, __ia16_u32 *__ebx,
             __ia16_u32 *__ecx, __ia16_u32 *__edx) {
  __builtin_ia16_cpuid(__leaf, 0, __eax, __ebx, __ecx, __edx);
}

static __inline__ void __IA16_I486_FN_ATTRS
__ia16_cpuid_count(__ia16_u32 __leaf, __ia16_u32 __subleaf,
                   __ia16_u32 *__eax, __ia16_u32 *__ebx,
                   __ia16_u32 *__ecx, __ia16_u32 *__edx) {
  __builtin_ia16_cpuid(__leaf, __subleaf, __eax, __ebx, __ecx, __edx);
}

static __inline__ unsigned long long __IA16_PENTIUM_FN_ATTRS __ia16_rdtsc(void) {
  return __builtin_ia16_rdtsc();
}

static __inline__ unsigned long long __IA16_PENTIUM_FN_ATTRS
__ia16_rdmsr(__ia16_u32 __index) {
  return __builtin_ia16_rdmsr(__index);
}

static __inline__ void __IA16_PENTIUM_FN_ATTRS
__ia16_wrmsr(__ia16_u32 __index, unsigned long long __value) {
  __builtin_ia16_wrmsr(__index, __value);
}

static __inline__ __ia16_u32 __IA16_PENTIUM_FN_ATTRS __ia16_read_cr4(void) {
  return __builtin_ia16_read_cr4();
}

static __inline__ void __IA16_PENTIUM_FN_ATTRS
__ia16_write_cr4(__ia16_u32 __value) {
  __builtin_ia16_write_cr4(__value);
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
  return __builtin_ia16_cmpxchg8b(__address, __expected, __desired);
}

#undef __IA16_PENTIUM_FN_ATTRS
#undef __IA16_I486_FN_ATTRS
#undef __IA16_EFLAGS_FN_ATTRS
#undef __IA16_FLAGS_FN_ATTRS

#endif
