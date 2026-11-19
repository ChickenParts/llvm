// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -mmemory-model=tiny -Oz -S -emit-llvm %s -o - | FileCheck %s --check-prefixes=IA16,NEAR
// RUN: %clang -target ia16-none-elf -mmemory-model=small -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefixes=IA16,NEAR
// RUN: %clang -target ia16-none-elf -mmemory-model=medium -Oz -S -emit-llvm %s -o - | FileCheck %s --check-prefixes=IA16,NEAR
// RUN: %clang -target ia16-none-elf -mmemory-model=compact -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefixes=IA16,FAR
// RUN: %clang -target ia16-none-elf -mmemory-model=large -Oz -S -emit-llvm %s -o - | FileCheck %s --check-prefixes=IA16,FAR
// RUN: %clang -target x86_64-unknown-linux-gnu -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=NATIVE

#ifdef __ia16__
int normal;
int __near near_object;
int __far far_object;
// NEAR-DAG: @normal = {{.*}}global i16 0
// FAR-DAG: @normal = {{.*}}addrspace(4) global i16 0
// IA16-DAG: @near_object = {{.*}}addrspace(2) global i16 0
// IA16-DAG: @far_object = {{.*}}addrspace(4) global i16 0

extern int __far external;
static int __far forward __attribute__((weakref("external")));
int read_forward(void) { return forward; }

int __far defined;
static int __far backward __attribute__((weakref("defined")));
int read_backward(void) { return backward; }
// IA16-DAG: @external = extern_weak {{.*}}addrspace(4) global i16
// IA16-DAG: @defined = {{.*}}addrspace(4) global i16 0
#else
static const int alias __attribute__((weakref("external")));
const int *pointer(void) { return &alias; }
// NATIVE: @external = extern_weak global i32
// NATIVE-NOT: extern_weak constant
#endif
