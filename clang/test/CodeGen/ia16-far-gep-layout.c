// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=tiny -S -emit-llvm -o - %s | FileCheck %s --check-prefix=NEAR
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -S -emit-llvm -o - %s | FileCheck %s --check-prefix=NEAR
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=medium -S -emit-llvm -o - %s | FileCheck %s --check-prefix=NEAR
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -S -emit-llvm -o - %s | FileCheck %s --check-prefix=FAR
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -S -emit-llvm -o - %s | FileCheck %s --check-prefix=FAR
// NEAR: target datalayout = "{{.*}}-p:16:16-{{.*}}-p3:32:16:16:16-p4:32:16-
// FAR: target datalayout = "{{.*}}-p:32:16:16:16-{{.*}}-p3:32:16:16:16-p4:32:16-
char __far *advance(char __far *p, int n) { return p + n; }
long difference(char __far *a, char __far *b) { return a - b; }
// NEAR-LABEL: define{{.*}} @difference
// NEAR: ptrtoaddr ptr addrspace(3) {{.*}} to i16
// NEAR: ptrtoaddr ptr addrspace(3) {{.*}} to i16
// FAR-LABEL: define{{.*}} @difference
// FAR: ptrtoaddr ptr addrspace(3) {{.*}} to i16
// FAR: ptrtoaddr ptr addrspace(3) {{.*}} to i16
unsigned long bits(char __far *p) { return (unsigned long)p; }
// NEAR-LABEL: define{{.*}} @bits
// NEAR: ptrtoint ptr addrspace(3) {{.*}} to i32
// FAR-LABEL: define{{.*}} @bits
// FAR: ptrtoint ptr addrspace(3) {{.*}} to i32
