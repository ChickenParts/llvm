// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -O2 -S -emit-llvm -o - %s | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -O2 -S -emit-llvm -o - %s | FileCheck %s

typedef unsigned short __attribute__((address_space(7))) *cs_ptr;
extern unsigned short data_word;
cs_ptr fixed_offset = (cs_ptr)&data_word;
// CHECK: @fixed_offset = {{.*}}inttoptr (i16 ptrtoint (ptr{{( addrspace\(3\))?}} @data_word to i16) to ptr addrspace(7))
unsigned short read_cs_offset(unsigned short *p) {
  return *(cs_ptr)p;
}
// CHECK-LABEL: define{{.*}} @read_cs_offset
// CHECK: ptrtoint
// CHECK: inttoptr i16 {{.*}} to ptr addrspace(7)
// CHECK: load i16, ptr addrspace(7)
// CHECK: ret i16

unsigned short read_cs_at_stack_offset(void) {
  unsigned short local = 7;
  return *(cs_ptr)&local;
}
// CHECK-LABEL: define{{.*}} @read_cs_at_stack_offset
// CHECK: ptrtoint
// CHECK: inttoptr i16 {{.*}} to ptr addrspace(7)
// CHECK: load i16, ptr addrspace(7)
// CHECK: ret i16
