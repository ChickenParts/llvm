// RUN: %clang_cc1 -triple m68k-unknown-nextstep -std=gnu89 -fnext-pointer-target-qualifier-compat -emit-llvm -o - %s | FileCheck %s

typedef struct { void (*proc)(); } NXRegOpsVector[];
extern void NXRegisterOps(const NXRegOpsVector);
void NXRegisterOps(NXRegOpsVector r) { (void)r; }

// The qualified prototype and unqualified definition retain the NeXT pointer
// parameter ABI after their function types are merged.
// CHECK-LABEL: define{{.*}} void @NXRegisterOps(ptr
