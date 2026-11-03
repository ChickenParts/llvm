// RUN: %clang_cc1 -triple m68k-unknown-linux-gnu -std=c23 -Werror -Wno-noderef -emit-llvm -o - %s | FileCheck %s --implicit-check-not=addrspacecast
// RUN: %clang_cc1 -triple m68k-unknown-linux-gnu -std=c23 -Werror -Wno-noderef -emit-llvm -o - -DGNU_SPELLING %s | FileCheck %s --implicit-check-not=addrspacecast

#ifdef GNU_SPELLING
#define USER __attribute__((address_space(1), noderef))
#else
#define USER [[clang::address_space(1), clang::noderef]]
#endif

extern int consume(int USER *);
int load_and_call(int USER *p, int i) {
  return p[i] + consume(p);
}

// CHECK-LABEL: define{{.*}} i32 @load_and_call(ptr addrspace(1)
// CHECK: getelementptr inbounds i32, ptr addrspace(1)
// CHECK: load i32, ptr addrspace(1)
// CHECK: call i32 @consume(ptr addrspace(1)
