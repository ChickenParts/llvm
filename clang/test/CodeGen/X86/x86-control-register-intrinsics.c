// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=c23 -O2 -I %S/../../../lib/Headers -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=c23 -O2 -I %S/../../../lib/Headers -S -o - %s | FileCheck %s --check-prefix=ASM

#include <x86contextintrin.h>

unsigned long read_cr0_value(void) { return x86_read_cr0(); }
unsigned long read_cr4_value(void) { return x86_read_cr4(); }

unsigned long read_cr0_twice(void) {
  unsigned long first = x86_read_cr0();
  unsigned long second = x86_read_cr0();
  return first ^ second;
}

void discard_cr0_value(void) { (void)x86_read_cr0(); }
void discard_cr4_value(void) { (void)x86_read_cr4(); }

void store_then_read_cr0(unsigned long *address) {
  *address = 1;
  (void)x86_read_cr0();
}

// The reads must remain side-effecting even when their result is unused.
// IR-LABEL: define{{.*}} i32 @read_cr0_value()
// IR: call i32 @llvm.x86.read.cr0()
// IR-LABEL: define{{.*}} i32 @read_cr4_value()
// IR: call i32 @llvm.x86.read.cr4()
// IR-LABEL: define{{.*}} i32 @read_cr0_twice()
// IR: call i32 @llvm.x86.read.cr0()
// IR: call i32 @llvm.x86.read.cr0()
// IR-LABEL: define{{.*}} void @discard_cr0_value()
// IR: call i32 @llvm.x86.read.cr0()
// IR-LABEL: define{{.*}} void @discard_cr4_value()
// IR: call i32 @llvm.x86.read.cr4()
// IR-LABEL: define{{.*}} void @store_then_read_cr0(ptr
// IR: store i32 1, ptr
// IR: call i32 @llvm.x86.read.cr0()

// Check that the target intrinsics lower to actual control-register MOVs even
// when compiling for the 386 ISA floor. A CR4 read still requires runtime CPU
// qualification; the code-generation target does not supply that guarantee.
// ASM-LABEL: read_cr0_value:
// ASM: movl %cr0, %eax
// ASM-LABEL: read_cr4_value:
// ASM: movl %cr4, %eax
// ASM-LABEL: read_cr0_twice:
// ASM: movl %cr0, {{%e[a-z]+}}
// ASM: movl %cr0, {{%e[a-z]+}}
// ASM-LABEL: discard_cr0_value:
// ASM: movl %cr0, %eax
// ASM-LABEL: discard_cr4_value:
// ASM: movl %cr4, %eax
// ASM-LABEL: store_then_read_cr0:
// ASM: movl $1,
// ASM: movl %cr0,
