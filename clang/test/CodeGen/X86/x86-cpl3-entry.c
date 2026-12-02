// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -ffreestanding \
// RUN:   -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -ffreestanding \
// RUN:   -mrelocation-model static -O2 -S -o - %s | FileCheck %s --check-prefix=ASM

#include <x86contextintrin.h>
#include <x86interruptintrin.h>

// IR-LABEL: define dso_local void @enter_client()
// IR: call void @llvm.x86.enter.cpl3.32(ptr
// IR: unreachable
// ASM-LABEL: enter_client:
// ASM: cli
// ASM: andl $4053
// ASM: iretl
void enter_client(void) {
  x86_enter_cpl3_32((x86_context32_t){
      .eax = 1,
      .ds = 0x2b,
      .es = 0x2b,
      .eip = 0x1234,
      .cs = 0x23,
      .eflags = 0x202,
      .esp = 0x700000,
      .ss = 0x2b,
  });
}

// IR: define dso_local void @user_interrupt(ptr noundef %state) #[[ATTR:[0-9]+]]
// IR: store i32 305419896, ptr %eax, align 4
// IR: store i32 %xor, ptr %eflags, align 4
// ASM-LABEL: user_interrupt:
// ASM: iretl
[[clang::x86_owned_cpl3_interrupt32(32, 40)]]
void user_interrupt(x86_owned_cpl3_interrupt32_state_t *state) {
  state->eax = 0x12345678;
  state->eflags ^= 1;
}

// IR: define dso_local zeroext i16 @task_registers(i16 noundef zeroext %selector)
// IR: call void @llvm.x86.ltr(i16
// IR: call i16 @llvm.x86.str()
// IR: attributes #[[ATTR]] = {{.*noipa.*noinline.*"disable-tail-calls"="true".*"x86-owned-cpl3-interrupt32-data-selector"="32".*"x86-owned-cpl3-interrupt32-extra-selector"="40".*}}
// ASM-LABEL: task_registers:
// ASM: ltrw
// ASM: strw
unsigned short task_registers(unsigned short selector) {
  x86_ltr(selector);
  return x86_str();
}
