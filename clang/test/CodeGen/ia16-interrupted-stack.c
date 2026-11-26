// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -std=gnu23 -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -std=gnu23 -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=OPT
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -std=gnu23 -O2 -mllvm -verify-machineinstrs -emit-obj -o %t %s

#include <ia16intrin.h>
extern unsigned short bottom[], top[], scratch[6];
extern unsigned char segment[];
extern volatile unsigned long snapshot;
[[gnu::interrupt, clang::ia16_private_stack(bottom, top, scratch)]]
void handler(ia16_interrupt_frame_ptr_t frame) {
  snapshot = ia16_interrupted_stack();
}
// CHECK-LABEL: define{{.*}} x86_intrcc void @handler(
// CHECK: call{{.*}} ptr addrspace(2) @llvm.frameaddress.p2(i32 0)
// CHECK: getelementptr i8, ptr addrspace(2) {{.*}}, i16 8
// CHECK: load i16, ptr addrspace(2) {{.*}}, align 1
// CHECK: getelementptr i8, ptr addrspace(2) {{.*}}, i16 10
// CHECK: load i16, ptr addrspace(2) {{.*}}, align 1
// CHECK: shl i32 {{.*}}, 16
// CHECK: or i32
// OPT-LABEL: define{{.*}} x86_intrcc void @handler(
// OPT: call{{.*}} ptr addrspace(2) @llvm.frameaddress.p2(i32 0)
// OPT: store volatile i32

[[gnu::interrupt, clang::ia16_private_stack(bottom, top, scratch, segment)]]
void selected_segment(ia16_interrupt_frame_ptr_t frame) {
  snapshot = ia16_interrupted_stack();
}
// CHECK-LABEL: define{{.*}} x86_intrcc void @selected_segment(
// CHECK: call{{.*}} ptr addrspace(2) @llvm.frameaddress.p2(i32 0)
// CHECK: getelementptr i8, ptr addrspace(2) {{.*}}, i16 8
// OPT-LABEL: define{{.*}} x86_intrcc void @selected_segment(
// OPT: call{{.*}} ptr addrspace(2) @llvm.frameaddress.p2(i32 0)
// OPT: store volatile i32
