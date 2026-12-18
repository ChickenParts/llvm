// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -std=gnu23 -DCPU8086 -fsyntax-only -verify=baseline %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -std=gnu23 -DCPU386 -fsyntax-only -verify=cpu386 %s
// RUN: %clang_cc1 -triple x86_64-none-elf -std=gnu23 -DOTHER_TARGET -fsyntax-only -verify=other %s

#if defined(CPU8086)
void baseline32(void *regs) {
  __builtin_ia16_intcall32(0x15, regs); // baseline-error {{full-width IA16 INT call requires a function target of 80386 or later}}
  __builtin_ia16_intcall32_full(0x15, regs); // baseline-error {{full-width IA16 INT call requires a function target of 80386 or later}}
}

__attribute__((target("arch=i386")))
void runtime_checked_386_path(void *regs) {
  __builtin_ia16_intcall32(0x15, regs);
  __builtin_ia16_intcall32_full(0x67, regs);
}

__attribute__((target("arch=i386")))
void invalid_vectors(void *regs, int vector) {
  __builtin_ia16_intcall32(vector, regs); // baseline-error {{must be a constant integer}}
  __builtin_ia16_intcall32(-1, regs); // baseline-error {{outside the valid range}}
  __builtin_ia16_intcall32(256, regs); // baseline-error {{outside the valid range}}
  __builtin_ia16_intcall32_full(vector, regs); // baseline-error {{must be a constant integer}}
  __builtin_ia16_intcall32_full(256, regs); // baseline-error {{outside the valid range}}
}

void legacy_16bit_call(void *regs) {
  __builtin_ia16_intcall(0x15, regs);
}
#elif defined(CPU386)
void cpu_floor_386(void *regs) {
  __builtin_ia16_intcall32(0x15, regs);
  __builtin_ia16_intcall32_full(0x67, regs);
}

__attribute__((target("arch=8086")))
void overridden_8086(void *regs) {
  __builtin_ia16_intcall32(0x15, regs); // cpu386-error {{full-width IA16 INT call requires a function target of 80386 or later}}
}
#else
void other_target(void *regs) {
  __builtin_ia16_intcall32(0x15, regs); // other-error {{builtin is not supported on this target}}
  __builtin_ia16_intcall32_full(0x67, regs); // other-error {{builtin is not supported on this target}}
}
#endif
