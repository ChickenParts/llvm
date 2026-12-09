// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -fno-stack-protector -Wno-excessive-regsave -O2 \
// RUN:   -emit-llvm -o - %s | FileCheck %s --check-prefixes=O2,IA16
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -fno-stack-protector -Wno-excessive-regsave -Oz \
// RUN:   -emit-llvm -o - %s | FileCheck %s --check-prefixes=OZ,IA16

typedef struct {
  unsigned short ip, cs, flags;
} interrupt_frame_t;
typedef interrupt_frame_t __attribute__((address_space(2))) *frame_ptr_t;

extern volatile unsigned short dynamic_size;

[[gnu::interrupt]] void exact_constant(frame_ptr_t frame) {
  (void)frame;
  volatile unsigned char __attribute__((address_space(2))) *p =
      __builtin_ia16_alloca_exact(5);
  p[0] = 1;
}

[[gnu::interrupt]] void exact_variable(frame_ptr_t frame) {
  (void)frame;
  volatile unsigned short n = dynamic_size | 1;
  volatile unsigned char __attribute__((address_space(2))) *p =
      __builtin_ia16_alloca_exact(n);
  p[0] = 2;
}

// IA16-LABEL: define{{.*}} void @exact_constant(
// IA16: call ptr addrspace(2) @llvm.x86.ia16.alloca.exact(i16 5)
// IA16-LABEL: define{{.*}} void @exact_variable(
// IA16: call ptr addrspace(2) @llvm.x86.ia16.alloca.exact(i16
// O2: @llvm.x86.ia16.alloca.exact
// OZ: @llvm.x86.ia16.alloca.exact
