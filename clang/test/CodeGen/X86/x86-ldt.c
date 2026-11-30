// REQUIRES: x86-registered-target
// RUN: %clang -target i386-unknown-none-elf -O2 -I %S/../../../lib/Headers -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target i386-unknown-none-elf -m32 -O2 -I %S/../../../lib/Headers -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target i386-unknown-none-elf -m16 -O2 -I %S/../../../lib/Headers -S %s -o - | FileCheck %s --check-prefix=ASM

#include <x86contextintrin.h>

unsigned short read_task(void) { return x86_sldt(); }
unsigned int read_task_extended(void) { return x86_sldt(); }
void write_task(unsigned short selector) { x86_lldt(selector); }

unsigned short ordered_task_access(unsigned short selector) {
  extern unsigned short publication;
  publication = 1;
  x86_lldt(selector);
  unsigned short active = x86_sldt();
  publication = active;
  return active;
}

// IR-LABEL: define{{.*}} i16 @read_task(
// IR: call i16 @llvm.x86.sldt()
// IR-LABEL: define{{.*}} i32 @read_task_extended(
// IR: call i16 @llvm.x86.sldt()
// IR: zext i16 {{.*}} to i32
// IR-LABEL: define{{.*}} void @write_task(i16
// IR: call void @llvm.x86.lldt(i16
// IR-LABEL: define{{.*}} i16 @ordered_task_access(
// IR: store i16 1, ptr @publication
// IR: call void @llvm.x86.lldt(i16
// IR: call i16 @llvm.x86.sldt()
// IR: store i16 {{.*}}, ptr @publication

// ASM-LABEL: read_task:
// ASM: sldt{{w?}} {{.*}}%ax
// ASM-LABEL: read_task_extended:
// ASM: sldt{{w?}} {{.*}}%ax
// ASM: movzwl %ax, %eax
// ASM-LABEL: write_task:
// ASM: lldt{{w?}} {{.*}}%{{[a-z]+}}
