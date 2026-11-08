// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=medium -std=c23 -fwatcom-compat -emit-llvm -o - %s | FileCheck %s
extern unsigned short resident_segment[];
#pragma aux f "f" parm [ds si]
[[clang::ia16_loadds(resident_segment)]]
unsigned f(unsigned char __far *) __attribute__((address_space(5)));
[[clang::ia16_loadds(resident_segment)]]
unsigned f(unsigned char __far *p) __attribute__((address_space(5))) {
  return p != 0;
}
// CHECK: define{{.*}} x86_watcallcc {{.*}} @f({{.*}}) addrspace(5) #[[F:[0-9]+]]
// CHECK: attributes #[[F]] = {{.*}}"ia16-loadds"{{.*}}"ia16-loadds-segment"="_resident_segment"{{.*}}"watcom_parm_regs"="si,ds"
