// REQUIRES: x86-registered-target
// Forward/backward pragma placement and multiple directives share one
// annotation payload each; the payload must be read before the annotation
// token is consumed (assertion builds). Each form lowers genuinely.
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -emit-llvm -o - %s | FileCheck %s

// Forward pragma (before any declaration) applies at the next declaration.
#pragma aux fwd_target parm [bx]
extern int fwd_target(int);
extern int fwd_target(int);
// CHECK: declare{{.*}} x86_watcallcc {{.*}} @fwd_target

// Backward pragma (after declarations) updates all redeclarations.
extern int back_target(int);
extern int back_target(int);
#pragma aux back_target parm [bx]
// CHECK: declare{{.*}} x86_watcallcc {{.*}} @back_target

// Multiple directives in one TU each apply independently.
#pragma aux multi_a parm caller []
int multi_a(unsigned short a, unsigned short b);
#pragma aux multi_b parm routine []
int multi_b(unsigned short a, unsigned short b);
// CHECK: declare{{.*}} @multi_a(
// CHECK: declare{{.*}} x86_stdcall16cc {{.*}} @multi_b

int probe_fwd(int x) { return fwd_target(x); }
int probe_back(int x) { return back_target(x); }
int probe_multi(unsigned short a, unsigned short b) {
  return multi_a(a, b) + multi_b(a, b);
}
