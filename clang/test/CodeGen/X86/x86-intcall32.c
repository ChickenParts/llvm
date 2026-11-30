// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=gnu23 -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang -target i386-unknown-none-elf -std=gnu23 -O0 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target i386-unknown-none-elf -std=gnu23 -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target i386-unknown-none-elf -std=gnu23 -Oz -mllvm -verify-machineinstrs -S %s -o /dev/null

void call_record(void *regs) {
  __builtin_x86_intcall32(0x31, regs);
}

unsigned flags_live_across(void *regs, unsigned lhs, unsigned rhs) {
  unsigned result = lhs < rhs;
  __builtin_x86_intcall32(0x31, regs);
  return result;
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
