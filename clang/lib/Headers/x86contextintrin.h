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
