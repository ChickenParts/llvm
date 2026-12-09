// RUN: %clang --target=i386-pc-msdos -march=i386 -ffreestanding -O0 -mgeneral-regs-only -S -o - %s | FileCheck %s
// RUN: %clang --target=i386-pc-msdos -march=i386 -ffreestanding -O2 -mgeneral-regs-only -S -o - %s | FileCheck %s
// RUN: %clang --target=i386-unknown-none-elf -march=i386 -ffreestanding -Oz -mgeneral-regs-only -S -o - %s | FileCheck %s

extern volatile unsigned int floor, entry_sp, allocated_sp;

__attribute__((interrupt)) void exact(void *frame) {
  (void)frame;
  unsigned int sp = (unsigned int)__builtin_stack_address();
  void *p = __builtin_x86_alloca_exact(sp - floor);
  entry_sp = sp;
  allocated_sp = (unsigned int)p;
}

// CHECK-LABEL: exact:
// CHECK-NOT: andl {{.*}}, %esp
// CHECK:     iretl

__attribute__((interrupt)) void ordinary(void *frame) {
  (void)frame;
  entry_sp = (unsigned int)__builtin_stack_address();
}

// CHECK-LABEL: ordinary:
// CHECK:       andl $-16, %esp
// CHECK:       iretl

__attribute__((interrupt)) void over_aligned(void *frame) {
  (void)frame;
  _Alignas(32) volatile unsigned char local;
  local = 0;
  entry_sp = (unsigned int)&local;
  allocated_sp = (unsigned int)__builtin_x86_alloca_exact(5);
}

// CHECK-LABEL: over_aligned:
// CHECK:       andl $-32, %esp
// CHECK:       iretl
