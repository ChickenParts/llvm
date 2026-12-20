// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=small -std=gnu23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -mmemory-model=small -std=gnu23 -fsyntax-only -verify=cpu %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=large -std=gnu23 -fsyntax-only -verify=model %s
// RUN: %clang_cc1 -triple x86_64-none-elf -std=gnu23 -fsyntax-only -verify=other %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=small -std=gnu23 -DTEST_TARGET_ATTR_LATER -fsyntax-only -verify=attr %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -mmemory-model=small -std=gnu23 -DTEST_TARGET_ATTR_8086 -fsyntax-only -verify=attr8086 %s

// expected-no-diagnostics
// attr8086-no-diagnostics

typedef struct {
  unsigned short ax, bx, cx, dx, si, di, bp;
  unsigned short ds, es, ss, sp, cs, ip, flags;
} ia16_context_t;

#if !defined(TEST_TARGET_ATTR_8086)
void good(ia16_context_t context) {
  __builtin_ia16_context_transfer(
      context.ax, context.bx, context.cx, context.dx, context.si,
      context.di, context.bp, context.ds, context.es, context.ss,
      context.sp, context.cs, context.ip, context.flags); // cpu-error@-3 {{requires an 8086 target}} model-error@-3 {{requires the tiny or small memory model}} other-error@-3 {{builtin is not supported on this target}}
}
void record(const void __attribute__((address_space(2))) *context) {
  __builtin_ia16_context_transfer_record(context); // cpu-error {{requires an 8086 target}} model-error {{requires the tiny or small memory model}} other-error {{builtin is not supported on this target}}
}
#endif

#if defined(TEST_TARGET_ATTR_LATER)
__attribute__((target("arch=80386")))
void later_target(ia16_context_t context) {
  __builtin_ia16_context_transfer(
      context.ax, context.bx, context.cx, context.dx, context.si,
      context.di, context.bp, context.ds, context.es, context.ss,
      context.sp, context.cs, context.ip, context.flags); // attr-error@-3 {{requires an 8086 target}}
}
#endif

#if defined(TEST_TARGET_ATTR_8086)
__attribute__((target("arch=8086")))
void baseline_target(ia16_context_t context) {
  __builtin_ia16_context_transfer(
      context.ax, context.bx, context.cx, context.dx, context.si,
      context.di, context.bp, context.ds, context.es, context.ss,
      context.sp, context.cs, context.ip, context.flags);
}
#endif
