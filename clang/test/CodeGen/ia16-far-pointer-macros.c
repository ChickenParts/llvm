// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -O2 -emit-llvm -o - %s | FileCheck %s

// Segment extraction must not narrow the packed far pointer to a 16-bit int.
// CHECK-LABEL: define{{.*}} i16 @far_segment(
// CHECK: ret i16 4660
unsigned short far_segment(void) {
  return FP_SEG(MK_FP(0x1234, 0x5678));
}

// CHECK-LABEL: define{{.*}} i16 @high_segment(
// CHECK: ret i16 -1
unsigned short high_segment(void) {
  return FP_SEG(MK_FP(0xffff, 0x1234));
}

// A near pointer must acquire its data segment before extraction.
// CHECK-LABEL: define{{.*}} i16 @near_segment(
// CHECK: [[FAR:%.*]] = addrspacecast ptr %{{.*}} to ptr addrspace(3)
// CHECK: [[BITS:%.*]] = ptrtoint ptr addrspace(3) [[FAR]] to i32
// CHECK: lshr i32 [[BITS]], 16
unsigned short near_segment(void *p) {
  return FP_SEG(p);
}

// CHECK-LABEL: define{{.*}} i16 @far_offset(
// CHECK: ret i16 22136
unsigned short far_offset(void) {
  return FP_OFF(MK_FP(0x1234, 0x5678));
}
