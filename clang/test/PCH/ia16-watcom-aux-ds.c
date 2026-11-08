// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -std=c23 -fwatcom-compat -emit-pch -x c-header %s -o %t.pch
// RUN: %clang_cc1 -triple ia16-pc-msdos -std=c23 -fwatcom-compat -include-pch %t.pch -emit-llvm %s -o - | FileCheck %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -std=c23 -fwatcom-compat -include %s -emit-llvm %s -o - | FileCheck %s
#ifndef AUX_DS_PCH
#define AUX_DS_PCH
extern unsigned short resident_segment[];
#pragma aux persisted_ds parm [ds si] value [ds bx] modify exact [bx]
[[clang::ia16_loadds(resident_segment)]]
unsigned char __far *persisted_ds(unsigned char __far *);
#else
unsigned char __far *persisted_ds(unsigned char __far *p) { return p + 1; }
// CHECK: define{{.*}} x86_watcallcc{{.*}} @persisted_ds_{{.*}} #[[DEF:[0-9]+]]
// CHECK: attributes #[[DEF]] = {{.*}}"ia16-loadds"{{.*}}"ia16-loadds-segment"="_resident_segment"{{.*}}"watcom_modify_exact"="bx"{{.*}}"watcom_parm_regs"="si,ds"{{.*}}"watcom_value_regs"="bx,ds"
#endif
