// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -DCPU8086 -std=gnu23 -fsyntax-only -verify=baseline %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -DCPU386 -std=gnu23 -fsyntax-only -verify=cpu386 %s
// RUN: %clang_cc1 -triple x86_64-none-elf -std=gnu23 -DOTHER_TARGET -fsyntax-only -verify=other %s
// cpu386-no-diagnostics

#ifndef OTHER_TARGET
void valid(unsigned short word, void *regs) {
  __builtin_ia16_intcall_push(0x2f, word, regs);
  __builtin_ia16_intcall_push(0, 0, regs);
  __builtin_ia16_intcall_push(255, 0xffff, regs);
}

#if defined(CPU8086)
void invalid_vectors(int vector, unsigned short word, void *regs) {
  __builtin_ia16_intcall_push(vector, word, regs); // baseline-error {{must be a constant integer}}
  __builtin_ia16_intcall_push(-1, word, regs); // baseline-error {{outside the valid range}}
  __builtin_ia16_intcall_push(256, word, regs); // baseline-error {{outside the valid range}}
}
#endif

#if defined(CPU386)
__attribute__((target("arch=8086")))
void overridden_8086(unsigned short word, void *regs) {
  __builtin_ia16_intcall_push(0x2f, word, regs);
}
#endif
#else
void unsupported_target(unsigned short word, void *regs) {
  __builtin_ia16_intcall_push(0x2f, word, regs); // other-error {{builtin is not supported on this target}}
}
#endif
