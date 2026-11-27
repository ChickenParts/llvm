// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=i386 -std=c23 -O2 -S %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -march=i386 -std=c23 -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=i386 -std=c23 -O2 -c %s -o %t.o
// RUN: not %clang -target ia16-none-elf -march=8086 -std=c23 -O2 -c %s -o %t.bad.o 2>&1 | FileCheck %s --check-prefix=OLDCPU
#include <ia16intrin.h>

_Static_assert(sizeof(ia16_descriptor_table_t) == 6, "GDTR/IDTR image");
_Static_assert(__builtin_offsetof(ia16_descriptor_table_t, base) == 2, "base offset");
void tables(ia16_descriptor_table_t *p) {
  __ia16_sgdt(p); __ia16_sidt(p); __ia16_lgdt(p); __ia16_lidt(p);
}
unsigned long mode(void) { return __ia16_read_cr0(); }
void enter(ia16_mode_segments_t s) { __ia16_enter_protected_mode(s); }
void leave(ia16_mode_segments_t s) { __ia16_leave_protected_mode(s); }
// IR-LABEL: define{{.*}} @tables(
// IR: call{{.*}} void @llvm.x86.ia16.sgdt
// IR: call{{.*}} void @llvm.x86.ia16.sidt
// IR: call{{.*}} void @llvm.x86.ia16.lgdt
// IR: call{{.*}} void @llvm.x86.ia16.lidt
// IR-LABEL: define{{.*}} @mode(
// IR: call{{.*}} void @llvm.x86.ia16.read.cr0
// IR-LABEL: define{{.*}} @enter(
// IR: call{{.*}} void @llvm.x86.ia16.mode.switch
// IR-LABEL: define{{.*}} @leave(
// IR: call{{.*}} void @llvm.x86.ia16.mode.switch
// CHECK-LABEL: tables:
// CHECK: sgdtl
// CHECK: sidtl
// CHECK: lgdtl
// CHECK: lidtl
// CHECK-LABEL: mode:
// CHECK: movl %cr0, %eax
// CHECK-LABEL: enter:
// CHECK: movl %cr0, %eax
// CHECK: orl $1, %eax
// CHECK-NEXT: movl %eax, %cr0
// CHECK-NEXT: ljmpw
// OLDCPU: requires target feature 'isa-386'
// CHECK-LABEL: leave:
// CHECK: movl %cr0, %eax
// CHECK: andl $-2, %eax
// CHECK-NEXT: movl %eax, %cr0
// CHECK-NEXT: ljmpw
