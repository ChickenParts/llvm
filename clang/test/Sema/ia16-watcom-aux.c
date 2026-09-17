// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple=ia16-pc-msdos -emit-llvm -o - %s 2>&1 | FileCheck --check-prefix=CHECK-NOPROFILE %s

// parm caller [] selects the caller-stack ABI: plain stack convention in IR
// (caller pops; the reference emits 'add sp,N' after CALL).
#pragma aux caller_fn parm caller []
int caller_fn(unsigned short a, unsigned short b);
// CHECK: call x86_stdcall{{.*}} @siclob() #{{[0-9]+}}
// CHECK: declare i16 @caller_fn(
// CHECK-NOPROFILE: warning: '#pragma aux' ignored without -fwatcom-compat

// parm routine [] selects the routine-stack ABI: callee pops (x86_stdcallcc
// on IA-16 lowers to X86_StdCall16: stack args + 'retw $N').
#pragma aux routine_fn parm routine []
int routine_fn(unsigned short a, unsigned short b);
// CHECK: declare{{.*}} x86_stdcall{{.*}} @routine_fn
// CHECK: declare{{.*}} x86_watcallcc {{.*}} @bx_fn
// CHECK: declare{{.*}} x86_watcallcc {{.*}} @bx_cx_fn
// CHECK: declare{{.*}} x86_watcallcc {{.*}} @under_fn
// CHECK: declare{{.*}} x86_watcallcc {{.*}} @_renamed
// CHECK: declare{{.*}} x86_stdcall{{.*}} @dxret
// CHECK: declare{{.*}} x86_stdcall{{.*}} @siclob
// CHECK: attributes {{.*}}watcom_value_dx
// CHECK: attributes {{.*}}watcom_modify_si

// parm [bx] puts the first argument in BX (watcall backend, 1 reg arg).
#pragma aux bx_fn parm [bx]
int bx_fn(unsigned short a);

// parm [bx] [cx] keeps two distinct groups: BX then CX (2 reg args).
#pragma aux bx_cx_fn parm [bx] [cx]
int bx_cx_fn(unsigned short a, unsigned short b);

// Underscored spellings are valid.
#pragma aux under_fn __parm [__bx] __value [__dx] __modify [__si]
int under_fn(unsigned short a);

// A string symbol pattern names the assembler symbol (alias pattern).
#pragma aux renamed "_renamed" parm [bx]
int renamed(unsigned short a);

// value [dx] records the DX-return contract in IR.
#pragma aux dxret value [dx] parm routine []
int dxret(void);

// modify [si] records the SI-clobber contract on call sites in IR.
#pragma aux siclob parm routine [] modify [si]
void siclob(void);

void use_all(void) {
  (void)caller_fn(0x1234, 0x5678);
  (void)routine_fn(0x1234, 0x5678);
  (void)bx_fn(0x1234);
  (void)bx_cx_fn(0x1234, 0x5678);
  (void)under_fn(0x1234);
  (void)renamed(0x1234);
  (void)dxret();
  siclob();
}
