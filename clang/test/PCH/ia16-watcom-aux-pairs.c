// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -emit-pch -x c-header %s -o %t.pch
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -include-pch %t.pch -emit-llvm %s -o - | FileCheck %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -include %s -emit-llvm %s -o - | FileCheck %s

#ifndef AUX_PAIR_PCH
#define AUX_PAIR_PCH
#pragma aux persisted_pair parm [es di] value [es bx]
unsigned char __far *persisted_pair(unsigned char __far *);
#else
unsigned char __far *persisted_pair(unsigned char __far *);
unsigned char __far *use_pair(unsigned char __far *p) { return persisted_pair(p); }
// CHECK: call x86_watcallcc{{.*}} @persisted_pair_{{.*}} #[[CALL:[0-9]+]]
// CHECK: attributes #[[CALL]] = {{.*}}"watcom_parm_regs"="di,es"{{.*}}"watcom_value_regs"="bx,es"
#endif
