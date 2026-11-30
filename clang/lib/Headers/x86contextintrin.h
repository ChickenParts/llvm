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
static __inline__ __attribute__((__always_inline__, __nodebug__)) void
x86_lldt(unsigned short __selector) {
  __builtin_x86_lldt(__selector);
}
static __inline__ __attribute__((__always_inline__, __nodebug__)) unsigned short
x86_sldt(void) {
  return __builtin_x86_sldt();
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
#endif
