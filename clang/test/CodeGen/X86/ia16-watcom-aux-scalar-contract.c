// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -emit-llvm -o - %s | FileCheck %s

#pragma aux scalar parm [di] [cx] [dx] value [ax]
unsigned scalar(unsigned a, unsigned b, unsigned c);
unsigned call_scalar(void) { return scalar(11, 22, 33); }
// CHECK: call x86_watcallcc{{.*}} @scalar_{{.*}} #[[CALL:[0-9]+]]

unsigned definition(unsigned a, unsigned b, unsigned c);
#pragma aux definition parm [di] [cx] [dx]
unsigned definition(unsigned a, unsigned b, unsigned c) { return a + b + c; }
// CHECK: define{{.*}} x86_watcallcc i16 @definition_{{.*}} #[[DEF:[0-9]+]]

#pragma aux pair parm [cx dx] value [dx ax]
unsigned long pair(unsigned long);
#pragma aux far_pair parm [es di] value [es bx]
unsigned char __far *far_pair(unsigned char __far *);
unsigned long call_pair(unsigned long v) { return pair(v); }
// CHECK: call x86_watcallcc{{.*}} @pair_{{.*}} #[[PAIR:[0-9]+]]
unsigned char __far *call_far_pair(unsigned char __far *p) { return far_pair(p); }
// CHECK: call x86_watcallcc{{.*}} @far_pair_{{.*}} #[[FAR:[0-9]+]]

#pragma aux pointer parm [si] value [bx]
int *pointer(int *);
int *call_pointer(int *p) { return pointer(p); }
// CHECK: call x86_watcallcc{{.*}} @pointer_{{.*}} #[[PTR:[0-9]+]]
#pragma aux result_cx parm [ax] value [cx]
unsigned result_cx(unsigned);
#pragma aux result_si parm [ax] value [si]
unsigned result_si(unsigned);
#pragma aux result_di parm [ax] value [di]
unsigned result_di(unsigned);
unsigned call_word_results(void) { return result_cx(1) + result_si(2) + result_di(3); }
// CHECK: call x86_watcallcc{{.*}} @result_cx_{{.*}} #[[CX:[0-9]+]]
// CHECK: call x86_watcallcc{{.*}} @result_si_{{.*}} #[[SI:[0-9]+]]
// CHECK: call x86_watcallcc{{.*}} @result_di_{{.*}} #[[DI:[0-9]+]]

// CHECK-DAG: attributes #[[DEF]] = {{.*}}"watcom_parm_regs"="di,cx,dx"
// CHECK-DAG: attributes #[[CALL]] = {{.*}}"watcom_parm_regs"="di,cx,dx"
// CHECK-DAG: attributes #[[PAIR]] = {{.*}}"watcom_parm_regs"="dx,cx"{{.*}}"watcom_value_regs"="ax,dx"
// CHECK-DAG: attributes #[[FAR]] = {{.*}}"watcom_parm_regs"="di,es"{{.*}}"watcom_value_regs"="bx,es"
// CHECK-DAG: attributes #[[PTR]] = {{.*}}"watcom_parm_regs"="si"{{.*}}"watcom_value_regs"="bx"
// CHECK-DAG: attributes #[[CX]] = {{.*}}"watcom_value_regs"="cx"
// CHECK-DAG: attributes #[[SI]] = {{.*}}"watcom_value_regs"="si"
// CHECK-DAG: attributes #[[DI]] = {{.*}}"watcom_value_regs"="di"
