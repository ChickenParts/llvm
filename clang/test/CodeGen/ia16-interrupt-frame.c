// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu23 -O2 -Werror=unknown-attributes -emit-llvm -o - %s | FileCheck %s --check-prefix=OPT
// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu23 -Werror=unknown-attributes -emit-llvm -o - %s | FileCheck %s --implicit-check-not=' asm '

typedef struct { unsigned short ip, cs, flags; } ia16_interrupt_frame_t;
typedef ia16_interrupt_frame_t __attribute__((address_space(2))) *ia16_interrupt_frame_ptr_t;

// CHECK-LABEL: define{{.*}} x86_intrcc void @handler(ptr addrspace(2){{.*}}byref(
// CHECK-NOT: byval
// CHECK: and i16 {{.*}}, -2
[[gnu::interrupt]] void handler(ia16_interrupt_frame_ptr_t frame) {
  frame->flags &= (unsigned short)~1u;
}

// CHECK-LABEL: define{{.*}} x86_intrcc void @context(
// CHECK: call{{.*}} ptr addrspace(2) @llvm.frameaddress.p2(i32 0)
// CHECK: getelementptr i8, ptr addrspace(2) {{.*}}, i16 -16
[[gnu::interrupt]] void context(ia16_interrupt_frame_ptr_t frame) {
  unsigned short __attribute__((address_space(2))) *saved =
      __builtin_ia16_interrupt_registers();
  saved[2] = 0x1234;
}

// CHECK-LABEL: define{{.*}} void @chain(
// CHECK: call{{.*}} void @llvm.x86.ia16.firmware.register.frame(i16{{.*}}, i8 0, i8 3, i8 2)
void chain(unsigned long vector, void *regs) {
  __builtin_ia16_intrchain(vector, regs);
}

// OPT-LABEL: define{{.*}} x86_intrcc void @handler(
// OPT: and i16 {{.*}}, -2
// OPT: store i16 {{.*}}, ptr addrspace(2)
