// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu23 -O2 -emit-llvm -o - %s | FileCheck %s

typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;

unsigned long saved_vector;

[[gnu::interrupt]] void ordinary(frame_ptr_t frame) {
  if (frame->flags & 1)
    __builtin_ia16_iret_tailchain(saved_vector);
  frame->flags &= (unsigned short)~1;
}

[[gnu::interrupt, clang::ia16_loadds]] void loadds(frame_ptr_t frame) {
  if (frame->flags & 1)
    __builtin_ia16_iret_tailchain(saved_vector);
  frame->flags &= (unsigned short)~1;
}

// CHECK-LABEL: define dso_local x86_intrcc void @ordinary(
// CHECK: call{{.*}}@llvm.x86.ia16.iret.tailchain
// CHECK-LABEL: define dso_local x86_intrcc void @loadds(
// CHECK: call{{.*}}@llvm.x86.ia16.iret.tailchain
// CHECK: attributes #[[TAIL:[0-9]+]] = {{.*}}"ia16-iret-tailchain"{{.*}}
