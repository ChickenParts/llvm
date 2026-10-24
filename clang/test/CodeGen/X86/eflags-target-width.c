// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -emit-llvm -o /dev/null -verify=ia16 %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -emit-llvm -o /dev/null -verify=ia16 %s
// RUN: %clang_cc1 -triple x86_64-pc-linux-gnu -emit-llvm -o /dev/null -verify=wide %s
// RUN: %clang_cc1 -triple i386-pc-linux-gnu -emit-llvm -o - %s | FileCheck %s

// These builtins have unsigned-int signatures and require the 32-bit data
// model. A 386 CPU does not change IA16's unsigned int from 16 to 32 bits.
unsigned int read_flags(void) {
  return __builtin_ia32_readeflags_u32(); // ia16-error {{this builtin is only available on 32-bit targets}} wide-error {{this builtin is only available on 32-bit targets}}
}

void write_flags(unsigned int flags) {
  __builtin_ia32_writeeflags_u32(flags); // ia16-error {{this builtin is only available on 32-bit targets}} wide-error {{this builtin is only available on 32-bit targets}}
}

// CHECK-LABEL: define{{.*}} i32 @read_flags(
// CHECK: call i32 @llvm.x86.flags.read.u32()
// CHECK-LABEL: define{{.*}} void @write_flags(
// CHECK: call void @llvm.x86.flags.write.u32(i32
