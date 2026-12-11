// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fwatcom-compat -ffreestanding -fno-builtin -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fwatcom-compat -ffreestanding -fno-builtin -fno-optimize-sibling-calls -S %s -o - | FileCheck %s --check-prefix=DISABLED

struct regs { unsigned a, b, c, d; };
void dispatch(struct regs *);
[[gnu::noinline]] static void consume(unsigned long *q) {
  struct regs r = {(unsigned)q[0], (unsigned)q[1], 0, 0};
  dispatch(&r);
  q[0] = r.a;
}

// CHECK-LABEL: conditional:
// CHECK:       callw dispatch
// CHECK:       popw %bp
// CHECK:       jmp consume{{.*}}TAILCALL
// DISABLED-LABEL: conditional:
// DISABLED:       callw consume
void conditional(unsigned long *q, unsigned char fn) {
  unsigned long local[3] = {q[0], q[1], q[2]};
  if (fn == 1) {
    dispatch((struct regs *)local);
    q[2] = local[2];
    return;
  }
  consume(q);
}

int two(int, int);

// CHECK-LABEL: forward:
// CHECK-NOT:   {{[46]}}(%bp)
// CHECK:       jmp two{{.*}}TAILCALL
int forward(int a, int b) { return two(a, b); }

// CHECK-LABEL: swap:
// CHECK:       jmp two{{.*}}TAILCALL
int swap(int a, int b) { return two(b, a); }

// CHECK-LABEL: larger:
// CHECK:       callw two
// CHECK:       retw
int larger(int a) { return two(a, 1); }

// CHECK-LABEL: local_arg:
// CHECK:       callw dispatch
// CHECK:       retw
void local_arg(void) {
  struct regs r = {0};
  dispatch(&r);
}

typedef void (__attribute__((address_space(6))) far_func)(int);
extern far_func far_target;

// CHECK-LABEL: far_callee:
// CHECK:       lcallw
// CHECK:       retw
void far_callee(int arg) { far_target(arg); }

typedef int near_func(int);

// CHECK-LABEL: indirect:
// CHECK:       jmpw *%{{[acd]x}}{{.*}}TAILCALL
int indirect(near_func *target, int arg) { return target(arg); }

extern __attribute__((stdcall)) int pop_two(int, int);

// CHECK-LABEL: wrong_cleanup:
// CHECK:       callw _pop_two
// CHECK:       retw
int wrong_cleanup(int a, int b) { return pop_two(a, b); }

// CHECK-LABEL: _pop_match:
// CHECK:       jmp _pop_two{{.*}}TAILCALL
__attribute__((stdcall)) int pop_match(int a, int b) { return pop_two(b, a); }

extern __watcall int wat_three(int, int, int);

// CHECK-LABEL: preserves_bx:
// CHECK:       callw wat_three_
// CHECK:       retw
int preserves_bx(int a, int b, int c) { return wat_three(a, b, c); }

// CHECK-LABEL: wat_regs_:
// CHECK:       jmp wat_three_{{.*}}TAILCALL
__watcall int wat_regs(int a, int b, int c) { return wat_three(a, b, c); }
