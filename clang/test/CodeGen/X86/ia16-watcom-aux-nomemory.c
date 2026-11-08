// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -O2 -emit-llvm -o - %s | FileCheck %s
extern volatile unsigned port;
#pragma aux io parm routine [] modify nomemory
int io(void);
void use_io(void) {
  port = 1;
  (void)io();
  port = 2;
}
// CHECK-LABEL: define{{.*}} @use_io
// CHECK: store volatile i16 1
// CHECK: call{{.*}} @io() #[[CALL:[0-9]+]]
// CHECK: store volatile i16 2
// CHECK: attributes #[[CALL]] = {{.*}}"watcom_modify_nomemory"
