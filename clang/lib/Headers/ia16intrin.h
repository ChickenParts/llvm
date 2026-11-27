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

/* Full-width counterpart for BIOS interfaces which consume or return 386+
 * EAX, EBX, ECX, or EDX. SI/DI/BP and DS/ES remain their real-mode word
 * values. The target's returned FLAGS are captured; the input flags field is
 * ignored, as with __ia16_intcall. */
typedef struct {
  __ia16_u32 eax, ebx, ecx, edx;
  unsigned short si, di, bp, ds, es, flags;
} __ia16_regs32;
typedef __ia16_regs32 ia16_regs32_t;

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

/* Raw COM entry contracts use this stable by-value snapshot spelling.  The
 * policy values are positional operands of clang::ia16_raw_entry(). */
typedef ia16_context_t ia16_entry_snapshot_t;
enum {
  IA16_ENTRY_SEGMENT_CS = 1,
  IA16_ENTRY_SEGMENT_ZERO = 2,
  IA16_ENTRY_CLEAR_DF = 1,
  IA16_ENTRY_ENABLE_IF_AFTER_SETUP = 1,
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
 * outputs; flags captures the FLAGS value returned by the BIOS and its input
 * value is ignored. Compiler-visible GPRs, DS, ES, and SS:SP are preserved;
 * DF is cleared before returning to C. As for __ia16_intcall, the caller's IF
 * state follows the BIOS's IRET flags. The BIOS must preserve SS:SP and return
 * with IRET. Memory effects are unrestricted.
 */
#define __ia16_intcall32(__vector, __regs) \
  __builtin_ia16_intcall32((__vector), (__regs))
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
  } __packed;
  __packed.function = __target;
  unsigned short __result;
  typedef volatile unsigned short __attribute__((address_space(2)))
      *__stack_word_ptr;
  volatile unsigned short __record[5] = {
      __segment, __top, __bottom, __packed.word[1], __packed.word[0]};
  unsigned short __record_offset = (unsigned short)(__stack_word_ptr)__record;
  __asm__ volatile(
      "pushfw\n\t"
      "cli\n\t"
      "pushw %%si\n\t"
      "pushw %%di\n\t"
      "pushw %%es\n\t"
      "pushw %%ss:(%%si)\n\t"
      "pushw %%ss:2(%%si)\n\t"
      "pushw %%ss:4(%%si)\n\t"
      "pushw %%ss:6(%%si)\n\t"
      "pushw %%ss:8(%%si)\n\t"
      "movw %%ss, %%si\n\t"
      "movw %%sp, %%di\n\t"
      "movw %%si, %%es\n\t"
      "movw %%es:8(%%di), %%dx\n\t"
      "movw %%es:6(%%di), %%cx\n\t"
      "cmpw %%si, %%dx\n\t"
      "jne .Lia16_stack_switch%=\n\t"
      "movw %%di, %%bx\n\t"
      "addw $18, %%bx\n\t"
      "cmpw %%es:4(%%di), %%bx\n\t"
      "jb .Lia16_stack_switch%=\n\t"
      "cmpw %%cx, %%bx\n\t"
      "jae .Lia16_stack_switch%=\n\t"
      "movw %%di, %%cx\n"
      ".Lia16_stack_switch%=:\n\t"
      "movw %%dx, %%ss\n\t"
      "movw %%cx, %%sp\n\t"
      "pushw %%si\n\t"
      "pushw %%di\n\t"
      "pushw %%es:2(%%di)\n\t"
      "pushw %%es:(%%di)\n\t"
      "movw %%sp, %%si\n\t"
      "pushw %%es:16(%%di)\n\t"
      "popfw\n\t"
      "cld\n\t"
      "lcallw *%%ss:(%%si)\n\t"
      "cli\n\t"
      "addw $4, %%sp\n\t"
      "popw %%di\n\t"
      "popw %%si\n\t"
      "movw %%si, %%ss\n\t"
      "movw %%di, %%sp\n\t"
      "addw $10, %%sp\n\t"
      "popw %%es\n\t"
      "popw %%di\n\t"
      "popw %%si\n\t"
      "popfw"
      : "=a"(__result), "+S"(__record_offset)
      : "0"(__context)
      : "bx", "cx", "dx", "di", "cc", "memory");
  return __result;
}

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

/* Return and replace the raw 16-bit FLAGS image. These operations do not
 * normalize reserved bits or check whether a requested bit is writable. */
static __inline__ unsigned short __IA16_FLAGS_FN_ATTRS
__ia16_read_flags(void) {
  unsigned short __flags;
  __asm__ volatile("pushfw\n\tpopw %0"
                   : "=r"(__flags)
                   :
                   : "cc", "memory");
  return __flags;
}

static __inline__ void __IA16_FLAGS_FN_ATTRS
__ia16_write_flags(unsigned short __flags) {
  __asm__ volatile("pushw %0\n\tpopfw"
                   :
                   : "r"(__flags)
                   : "cc", "dirflag", "memory");
}

/* The 32-bit forms require an i386-or-later function target. Values cross the
 * inline-assembly boundary through memory so the 16-bit register allocator
 * never has to allocate a 32-bit general-purpose register. The memory
 * operands are accessed before (write) or after (read) the balanced stack
 * adjustment; none is SP-relative while SP is displaced. */
static __inline__ __ia16_u32 __IA16_EFLAGS_FN_ATTRS
__ia16_read_eflags(void) {
  __ia16_u32 __flags;
  __asm__ volatile("pushfl\n\tpopl %%eax\n\tmovl %%eax, %0"
                   : "=m"(__flags)
                   :
                   : "eax", "cc", "memory");
  return __flags;
}

static __inline__ void __IA16_EFLAGS_FN_ATTRS
__ia16_write_eflags(__ia16_u32 __flags) {
  __ia16_u32 __copy = __flags;
  __asm__ volatile("movl %0, %%eax\n\tpushl %%eax\n\tpopfl"
                   :
                   : "m"(__copy)
                   : "eax", "cc", "dirflag", "memory");
}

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
#undef __IA16_EFLAGS_FN_ATTRS
#undef __IA16_FLAGS_FN_ATTRS

#endif
