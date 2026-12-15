// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __X86CONTEXTINTRIN_H
#define __X86CONTEXTINTRIN_H
#if !defined(__i386__)
#error "This header requires 32-bit x86"
#endif
/* Same-privilege protected-mode context; see IA16ContextTransfer.rst. */
typedef struct x86_context32 {
  unsigned long eax, ebx, ecx, edx, esi, edi, ebp;
  unsigned short ds, es, fs, gs;
  unsigned long eip;
  unsigned short cs;
  unsigned long eflags, esp;
  unsigned short ss;
} x86_context32_t;
#if defined(__cplusplus)
static_assert(sizeof(x86_context32_t) == 56 &&
                  __builtin_offsetof(x86_context32_t, ds) == 28 &&
                  __builtin_offsetof(x86_context32_t, eip) == 36 &&
                  __builtin_offsetof(x86_context32_t, cs) == 40 &&
                  __builtin_offsetof(x86_context32_t, eflags) == 44 &&
                  __builtin_offsetof(x86_context32_t, esp) == 48 &&
                  __builtin_offsetof(x86_context32_t, ss) == 52,
              "bad x86 context32 layout");
#else
_Static_assert(sizeof(x86_context32_t) == 56 &&
                   __builtin_offsetof(x86_context32_t, ds) == 28 &&
                   __builtin_offsetof(x86_context32_t, eip) == 36 &&
                   __builtin_offsetof(x86_context32_t, cs) == 40 &&
                   __builtin_offsetof(x86_context32_t, eflags) == 44 &&
                   __builtin_offsetof(x86_context32_t, esp) == 48 &&
                   __builtin_offsetof(x86_context32_t, ss) == 52,
               "bad x86 context32 layout");
#endif
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_lldt(unsigned short __selector) {
  __builtin_x86_lldt(__selector);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) unsigned short
x86_sldt(void) {
  return __builtin_x86_sldt();
}
/* Control-register reads are privileged and require caller CPL 0. CR4 is not
 * implemented on the 386; callers must establish that the running CPU
 * implements CR4 before calling x86_read_cr4(), which otherwise raises #UD.
 * The compiler target does not perform this runtime CPU check. */
static __inline__ __attribute__((__always_inline__, __nodebug__)) unsigned long
x86_read_cr0(void) {
  return __builtin_x86_read_cr0();
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) unsigned long
x86_read_cr4(void) {
  return __builtin_x86_read_cr4();
}
/* The 32-bit GDTR/IDTR memory operand is a six-byte hardware image. Table
 * loads change the table registers only. Reload cached segment descriptors
 * separately when needed. All operations below are compiler memory barriers.
 * Table loads, LMSW, control-register accesses and INVLPG require CPL 0.
 */
typedef struct __attribute__((__packed__)) x86_descriptor_table {
  unsigned short limit;
  unsigned long base;
} x86_descriptor_table_t;

/* Identity-map the executing code and stack before setting CR0.PG.
 * INVLPG requires a 486 or later. On a 386, reload CR3 instead. Both INVLPG
 * and CR4 access below rely on the caller to check CPU support.
 */
static __inline__ __attribute__((__always_inline__, __nodebug__)) unsigned long
x86_read_cr2(void) {
  return __builtin_x86_read_cr2();
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) unsigned long
x86_read_cr3(void) {
  return __builtin_x86_read_cr3();
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_write_cr0(unsigned long __value) {
  __builtin_x86_write_cr0(__value);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_write_cr3(unsigned long __value) {
  __builtin_x86_write_cr3(__value);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_write_cr4(unsigned long __value) {
  __builtin_x86_write_cr4(__value);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_invlpg(const void *__address) {
  __builtin_x86_invlpg(__address);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_lgdt(const x86_descriptor_table_t *__table) {
  __builtin_x86_lgdt(__table);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_lidt(const x86_descriptor_table_t *__table) {
  __builtin_x86_lidt(__table);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_sgdt(x86_descriptor_table_t *__table) {
  __builtin_x86_sgdt(__table);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_sidt(x86_descriptor_table_t *__table) {
  __builtin_x86_sidt(__table);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_lmsw(unsigned short __value) {
  __builtin_x86_lmsw(__value);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) unsigned short
x86_smsw(void) {
  return __builtin_x86_smsw();
}
/* Debug-register access requires CPL 0 and an immediate index. DR4/DR5
 * are reserved. These aliases reuse the i386 debug-register intrinsics. */
#define x86_read_dr(__index) __readdr((__index))
#define x86_write_dr(__index, __value) __writedr((__index), (__value))

static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_ltr(unsigned short __selector) {
  __builtin_x86_ltr(__selector);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) unsigned short
x86_str(void) {
  return __builtin_x86_str();
}
#define x86_context_transfer32(...)                                            \
  do {                                                                         \
    const x86_context32_t __x86_context32_value__ = (__VA_ARGS__);             \
    __builtin_x86_context_transfer32(                                          \
        __x86_context32_value__.eax, __x86_context32_value__.ebx,              \
        __x86_context32_value__.ecx, __x86_context32_value__.edx,              \
        __x86_context32_value__.esi, __x86_context32_value__.edi,              \
        __x86_context32_value__.ebp, __x86_context32_value__.ds,               \
        __x86_context32_value__.es, __x86_context32_value__.fs,                \
        __x86_context32_value__.gs, __x86_context32_value__.eip,               \
        __x86_context32_value__.cs, __x86_context32_value__.eflags,            \
        __x86_context32_value__.esp, __x86_context32_value__.ss);              \
  } while (0)

/* Enter virtual-8086 mode using a nine-dword IRETD image on the current
 * ring-0 stack. Only the low words of EIP/ESP are used. All six segments
 * are real-mode paragraph values. The caller supplies IF and IOPL; VM is
 * forced, and NT and virtual-interrupt extension flags are cleared. The
 * current 32-bit ring-0 stack must have room for the 36-byte return frame
 * without overlapping the context record. The active TSS and page mappings
 * must be valid for the destination, and the live NT bit must be clear.
 * The transfer never returns.
 */
typedef x86_context32_t x86_v86_context_t;
#define x86_enter_v86(__context) __builtin_x86_enter_v86((__context))

/* Enter a ring-3 protected context using the current ring-0 stack. IOPL, NT,
 * VM, VIF and VIP are cleared by the compiler; ordinary status, TF, IF and DF
 * bits follow the requested context. */
#define x86_enter_cpl3_32(...)                                                  \
  do {                                                                         \
    const x86_context32_t __x86_cpl3_context__ = (__VA_ARGS__);                  \
    __builtin_x86_enter_cpl3_32(&__x86_cpl3_context__);                          \
  } while (0)

#define x86_enter_cpl3_16(context, return_stack_selector)                        \
  do {                                                                         \
    const x86_context32_t __x86_cpl3_context__ = (context);                       \
    __builtin_x86_enter_cpl3_16(&__x86_cpl3_context__, return_stack_selector);     \
  } while (0)

/* Resume a saved CPL3 context on a 486 or later. In addition to the normal
 * user flags, bit 18 follows the saved EFLAGS image. Privilege flags are
 * sanitized as on entry, and SS.B=0 uses the same provider stack alias. */
#define x86_resume_cpl3_32(...)                                                  \
  do {                                                                         \
    const x86_context32_t __x86_cpl3_context__ = (__VA_ARGS__);                  \
    __builtin_x86_resume_cpl3_32(&__x86_cpl3_context__);                         \
  } while (0)

#define x86_resume_cpl3_16(context, return_stack_selector)                       \
  do {                                                                         \
    const x86_context32_t __x86_cpl3_context__ = (context);                      \
    __builtin_x86_resume_cpl3_16(&__x86_cpl3_context__, return_stack_selector);  \
  } while (0)
#endif
