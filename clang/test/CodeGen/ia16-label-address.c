// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=gnu23 -O0 -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=gnu23 -O2 -c %s -o %t.o
// RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -c %s -o %t-small.o
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=medium -std=gnu23 -O2 -c %s -o %t-medium.o
// RUN: llvm-readobj -r %t-medium.o | FileCheck %s --check-prefix=MEDIUM
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=compact -std=gnu23 -O2 -c %s -o %t-compact.o
// RUN: llvm-readobj -r %t-compact.o | FileCheck %s --check-prefix=COMPACT
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=large -std=gnu23 -O2 -c %s -o %t-large.o
// RUN: llvm-readobj -r %t-large.o | FileCheck %s --check-prefix=LARGE
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=large -std=gnu23 -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=FAR-IR

// Use uintptr-width type, including far models.
typedef __UINTPTR_TYPE__ label_bits_t;

label_bits_t label_offset(void) {
  label_bits_t offset = (label_bits_t)&&target;
target:
  return offset;
}

int dispatch(unsigned slot) {
  static void *const targets[] = {&&zero, &&one};
  goto *targets[slot & 1];
zero:
  return 10;
one:
  return 20;
}

// CHECK: @dispatch.targets = internal constant [2 x ptr] [ptr inttoptr (i16 ptrtoint (ptr addrspace(1) blockaddress(@dispatch, %{{.*}}) to i16) to ptr), ptr inttoptr
// CHECK-LABEL: define {{.*}} @label_offset(
// CHECK: ptrtoint (ptr addrspace(1) blockaddress(@label_offset,
// CHECK-LABEL: define {{.*}} @dispatch(
// CHECK: indirectbr ptr
// RELOC: R_386_16

// MEDIUM-LABEL: .rel.fartext.label_offset {
// MEDIUM-NEXT: [[MO:0x[0-9A-F]+]] R_386_16 [[ML:\.Ltmp[0-9]+]]
// MEDIUM-NEXT: [[MO]] R_386_SUB16 [[ML]]!
// MEDIUM-NEXT: }
// MEDIUM-LABEL: .rel.data {
// MEDIUM: R_386_16 [[MT:\.Ltmp[0-9]+]]
// MEDIUM-NEXT: R_386_SUB16 [[MT]]!

// COMPACT-LABEL: .rel.text {
// COMPACT: [[CO:0x[0-9A-F]+]] R_386_16 [[CL:\.Ltmp[0-9]+]]
// COMPACT-NEXT: [[CO]] R_386_SUB16 [[CL]]!
// COMPACT-NEXT: R_386_SEG16 .text!
// COMPACT-LABEL: .rel.fardata.dispatch.targets {
// COMPACT: R_386_SEG16 .text!

// LARGE-LABEL: .rel.fartext.label_offset {
// LARGE: R_386_SEG16 .fartext.label_offset!
// LARGE-LABEL: .rel.fardata.dispatch.targets {
// LARGE: [[LO:0x[0-9A-F]+]] R_386_16 [[LL:\.Ltmp[0-9]+]]
// LARGE-NEXT: [[LO]] R_386_SUB16 [[LL]]!
// LARGE-NEXT: R_386_SEG16 .fartext.dispatch!

// FAR-IR: @dispatch.targets = internal addrspace(4) constant [2 x ptr addrspace(3)] [ptr addrspace(3) addrspacecast (ptr addrspace(1) blockaddress(@dispatch, %zero) to ptr addrspace(3))
// FAR-IR-LABEL: define {{.*}} @dispatch(
// FAR-IR: [[OFFSET:%.*]] = ptrtoint ptr addrspace(3) %indirect.goto.dest to i16
// FAR-IR: [[TARGET:%.*]] = inttoptr i16 [[OFFSET]] to ptr addrspace(7)
// FAR-IR: indirectbr ptr addrspace(7) [[TARGET]], [label %zero, label %one]
