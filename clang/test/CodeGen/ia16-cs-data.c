// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=tiny -S -emit-llvm -o - %s | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -S -emit-llvm -o - %s | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=medium -S -emit-llvm -o - %s | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -S -emit-llvm -o - %s | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -S -emit-llvm -o - %s | FileCheck %s

typedef volatile unsigned short __attribute__((address_space(7))) *cs_ptr;
extern volatile unsigned short __attribute__((address_space(7))) cs_word;
_Static_assert(sizeof(cs_ptr) == 2, "CS offsets are 16-bit in every model");
// CHECK: target datalayout = "{{.*}}-p7:16:16-
unsigned short read_cs(cs_ptr p) { return *p; }
// CHECK-LABEL: define{{.*}} @read_cs
// CHECK: load volatile i16, ptr addrspace(7)
void write_cs(cs_ptr p, unsigned short v) { *p = v; }
// CHECK-LABEL: define{{.*}} @write_cs
// CHECK: store volatile i16 {{.*}}, ptr addrspace(7)
unsigned short read_cs_global(void) { return cs_word; }
// CHECK-LABEL: define{{.*}} @read_cs_global
// CHECK: load volatile i16, ptr addrspace(7) @cs_word
