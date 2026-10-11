// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=small -std=gnu23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -mmemory-model=small -std=gnu23 -fsyntax-only -verify=cpu %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=large -std=gnu23 -fsyntax-only -verify=model %s
// RUN: %clang_cc1 -triple x86_64-none-elf -std=gnu23 -fsyntax-only -verify=other %s

typedef struct {
  unsigned short ax, bx, cx, dx, si, di, bp;
  unsigned short ds, es, ss, sp, cs, ip, flags;
} ia16_context_t;

void good(ia16_context_t context) {
  __builtin_ia16_context_transfer(
      context.ax, context.bx, context.cx, context.dx, context.si,
      context.di, context.bp, context.ds, context.es, context.ss,
      context.sp, context.cs, context.ip, context.flags);
}

void cpu(ia16_context_t context) {
  __builtin_ia16_context_transfer(
      context.ax, context.bx, context.cx, context.dx, context.si,
      context.di, context.bp, context.ds, context.es, context.ss,
      context.sp, context.cs, context.ip, context.flags); // cpu-error {{requires an 8086 target}}
}

void model(ia16_context_t context) {
  __builtin_ia16_context_transfer(
      context.ax, context.bx, context.cx, context.dx, context.si,
      context.di, context.bp, context.ds, context.es, context.ss,
      context.sp, context.cs, context.ip, context.flags); // model-error {{requires the tiny or small memory model}}
}

void other(void) {
  __builtin_ia16_context_transfer(
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0); // other-error {{builtin is not supported on this target}}
}
