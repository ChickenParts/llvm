// REQUIRES: x86-registered-target
// CodeGen: supported #pragma aux forms lower to real backend conventions.
// caller-stack: plain stack convention (caller pops).
// routine-stack: X86_StdCall16 callee cleanup ('retw $N').
// reg forms: x86_watcallcc with matching register arguments at the call.
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -emit-llvm -o - %s | FileCheck %s
// RUN: %clang --target=ia16-pc-msdos -fwatcom-compat -S -O1 -o - %s | FileCheck --check-prefix=CHECK-ASM %s

#pragma aux caller_fn parm caller []
int caller_fn(unsigned short a, unsigned short b);
#pragma aux routine_fn parm routine []
int routine_fn(unsigned short a, unsigned short b);
#pragma aux bx_fn parm [bx]
int bx_fn(unsigned short a);
#pragma aux bx_cx_fn parm [bx] [cx]
int bx_cx_fn(unsigned short a, unsigned short b);
#pragma aux dxret parm routine [] value [dx]
int dxret(void);
#pragma aux siclob parm routine [] modify [si]
void siclob(void);

// CHECK: define{{.*}} @call_sites(
// CHECK: call addrspace(1) i16 @caller_fn(
// CHECK: call x86_stdcall16cc addrspace(1) i16 @routine_fn(
// CHECK: call x86_watcallcc addrspace(1) i16 @bx_fn_{{[(]}}
// CHECK: call x86_watcallcc addrspace(1) i16 @bx_cx_fn_{{[(]}}
// CHECK: call x86_stdcall16cc addrspace(1) i16 @dxret() #{{[0-9]+}}
// CHECK: call x86_stdcall16cc addrspace(1) void @siclob() #{{[0-9]+}}
// CHECK: declare i16 @caller_fn(
// CHECK: declare{{.*}} x86_stdcall16cc {{.*}} @routine_fn
// CHECK: declare{{.*}} x86_watcallcc {{.*}} @bx_fn_
// CHECK: declare{{.*}} x86_watcallcc {{.*}} @bx_cx_fn_
// CHECK: declare{{.*}} x86_stdcall16cc {{.*}} @dxret
// CHECK: declare{{.*}} x86_stdcall16cc {{.*}} @siclob
// CHECK: attributes {{.*}} = {{.*}}"watcom_value_dx"
// CHECK: attributes {{.*}} = {{.*}}"watcom_modify_si"
// CHECK: attributes #{{[0-9]+}} = {{.*}}"watcom_modify_si"

int call_sites(unsigned short a, unsigned short b) {
  int r = caller_fn(a, b) + routine_fn(a, b) + bx_fn(a) + bx_cx_fn(a, b);
  dxret();
  siclob();
  return r;
}

// Callee definitions exercise real backend emission (not just external
// declares): routine cleanup must end in 'retw $N', register forms must
// emit their own labels.
#pragma aux routine_impl parm routine []
int routine_impl(unsigned short a, unsigned short b) { return a + b; }
#pragma aux bx_impl parm [bx]
int bx_impl(unsigned short a) { return a + 1; }
#pragma aux bx_cx_impl parm [bx] [cx]
int bx_cx_impl(unsigned short a, unsigned short b) { return a + b; }
#pragma aux dxret_impl parm routine [] value [dx]
int dxret_impl(void) { return 1; }
#pragma aux siclob_impl parm routine [] modify [si]
void siclob_impl(void) {}
// CHECK-ASM: routine_impl:
// CHECK-ASM: retw $4
// CHECK-ASM: bx_impl_:
// CHECK-ASM: bx_cx_impl_:
// CHECK-ASM: dxret_impl:
// CHECK-ASM: siclob_impl:
