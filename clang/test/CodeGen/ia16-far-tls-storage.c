// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -femulated-tls -O0 -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -femulated-tls -O2 -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -femulated-tls -O2 -mllvm -verify-machineinstrs -c %s -o /dev/null
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -femulated-tls -O0 -mllvm -verify-machineinstrs -c %s -o /dev/null

_Thread_local unsigned short global = 11;
unsigned short read_global(void) { return global; }
unsigned short read_static(void) {
  static _Thread_local unsigned short local;
  return ++local;
}
// CHECK-DAG: @global = {{.*}}thread_local {{.*}}addrspace(4) global i16 11
// CHECK-DAG: @read_static.local = {{.*}}thread_local {{.*}}addrspace(4) global i16 0
// CHECK: call {{.*}}ptr addrspace(4) @llvm.threadlocal.address.p4(ptr addrspace(4) {{.*}}@global)
// CHECK: addrspacecast ptr addrspace(4) {{.*}} to ptr addrspace(3)
// CHECK: load i16, ptr addrspace(3)
