// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -O2 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefixes=O2,X86
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -Oz -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefixes=OZ,X86
// RUN: not %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 \
// RUN:   -std=gnu23 -ffreestanding -O2 -S -o /dev/null %s \
// RUN:   2>&1 | FileCheck %s --check-prefix=CALL

extern volatile unsigned int dynamic_size;
extern void helper(void);

__attribute__((interrupt)) void exact_constant(void *frame) {
  (void)frame;
  volatile unsigned char *p = __builtin_x86_alloca_exact(5);
  p[0] = 1;
}

__attribute__((interrupt)) void exact_variable(void *frame) {
  (void)frame;
  volatile unsigned char *p =
      __builtin_x86_alloca_exact(dynamic_size | 1);
  p[0] = 2;
}

__attribute__((interrupt)) void exact_with_call(void *frame) {
  (void)frame;
  (void)__builtin_x86_alloca_exact(5);
  helper();
}

__attribute__((interrupt)) void exact_with_asm(void *frame) {
  (void)frame;
  (void)__builtin_x86_alloca_exact(5);
  asm volatile("nop");
}

// X86-LABEL: define{{.*}} void @exact_constant(
// X86: call ptr @llvm.x86.alloca.exact(i32 5)
// X86-LABEL: define{{.*}} void @exact_variable(
// X86: call ptr @llvm.x86.alloca.exact(i32
// O2: @llvm.x86.alloca.exact
// OZ: @llvm.x86.alloca.exact
// CALL: exact stack allocation cannot be used in a function that makes calls
// CALL: exact stack allocation cannot be used with inline assembly
