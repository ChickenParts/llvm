// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=gnu23 -O0 -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -std=gnu23 -O2 -c %s -o %t.o
// RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -c %s -o %t-small.o
// RUN: not %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=medium -std=gnu23 -O2 -c %s -o %t-medium.o 2>&1 | FileCheck %s --check-prefix=FAR
// RUN: not %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=compact -std=gnu23 -O2 -c %s -o %t-compact.o 2>&1 | FileCheck %s --check-prefix=FAR
// RUN: not %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=large -std=gnu23 -O2 -c %s -o %t-large.o 2>&1 | FileCheck %s --check-prefix=FAR

unsigned label_offset(void) {
  unsigned offset = (unsigned)&&target;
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
// FAR: error: GNU label addresses require IA-16 near code and near data
