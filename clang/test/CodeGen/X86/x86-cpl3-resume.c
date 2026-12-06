// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i486 -std=c23 \
// RUN:   -ffreestanding -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i486 -std=c23 \
// RUN:   -ffreestanding -mrelocation-model static -O2 -S -o - %s | FileCheck %s --check-prefix=ASM

#include <x86contextintrin.h>

// IR-LABEL: define{{.*}} @resume_b1(
// IR: call void @llvm.x86.resume.cpl3(ptr {{.*}}, i32 0)
// IR: unreachable
// ASM-LABEL: resume_b1:
// ASM: andl $266197
// ASM: orl $2
// ASM-NOT: lssl
// ASM: iretl
void resume_b1(x86_context32_t context) {
  x86_resume_cpl3_32(context);
}

// IR-LABEL: define{{.*}} @resume_b0(
// IR: call void @llvm.x86.resume.cpl3(ptr {{.*}}, i32 56)
// IR: unreachable
// ASM-LABEL: resume_b0:
// ASM: andl $266197
// ASM: orl $2
// ASM: lssl
// ASM-NEXT: iretl
void resume_b0(x86_context32_t context) {
  x86_resume_cpl3_16(context, 0x38);
}

// IR-LABEL: define{{.*}} @normal_launch(
// IR: call void @llvm.x86.enter.cpl3.16(ptr {{.*}}, i32 56)
// IR: unreachable
// ASM-LABEL: normal_launch:
// ASM: andl $4053
// ASM: lssl
// ASM-NEXT: iretl
void normal_launch(x86_context32_t context) {
  x86_enter_cpl3_16(context, 0x38);
}
