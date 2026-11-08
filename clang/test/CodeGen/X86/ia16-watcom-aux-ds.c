// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 -fwatcom-compat -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 -fwatcom-compat -O2 -flto=full -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 -fwatcom-compat -O2 -flto=thin -emit-llvm -o - %s | FileCheck %s
extern unsigned short resident_segment[];
#pragma aux dsdef parm [ds si] value [ax]
[[clang::ia16_loadds(resident_segment)]]
unsigned dsdef(unsigned char __far *p) { return p != 0; }
// CHECK: define{{.*}} x86_watcallcc {{.*}}i16 @dsdef_{{.*}} #[[DEF:[0-9]+]]

#pragma aux dsret parm [es di] value [ds bx] modify exact [bx ds]
unsigned char __far *dsret(unsigned char __far *p) { return p; }
// CHECK: define{{.*}} x86_watcallcc{{.*}} @dsret_{{.*}} #[[RET:[0-9]+]]

// CHECK-DAG: attributes #[[DEF]] = {{.*}}"ia16-loadds"{{.*}}"ia16-loadds-segment"="_resident_segment"{{.*}}"watcom_parm_regs"="si,ds"
// CHECK-DAG: attributes #[[RET]] = {{.*}}"watcom_modify_exact"="bx,ds"{{.*}}"watcom_parm_regs"="di,es"{{.*}}"watcom_value_regs"="bx,ds"
