// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=gnu23 -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang -target i386-unknown-none-elf -std=gnu23 -O0 -S %s -o - | FileCheck %s --check-prefix=ASM

void call_record(void *regs) {
  __builtin_x86_intcall32(0x31, regs);
}

// IR-LABEL: define{{.*}} void @call_record(
// IR: call void @llvm.x86.intcall32(i8 49, ptr

// ASM-LABEL: call_record:
// ASM: pushfl
// ASM-NEXT: pushal
// ASM: int $49
// ASM-NEXT: pushfl
// ASM-NEXT: pushal
// ASM: popal
// ASM-NEXT: popfl
