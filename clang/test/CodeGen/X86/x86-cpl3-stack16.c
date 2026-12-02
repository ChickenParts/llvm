// RUN: %clang_cc1 -triple i386-none-elf -ffreestanding -mrelocation-model static -O2 -S %s -o - | FileCheck %s
// REQUIRES: x86-registered-target

#include <x86contextintrin.h>
#include <x86interruptintrin.h>

void launch(x86_context32_t *client) {
  x86_enter_cpl3_16(*client, 0x58);
}

// CHECK-LABEL: launch:
// CHECK: lssl 84(%esp), %esp
// CHECK-NEXT: iretl

[[clang::x86_owned_cpl3_interrupt32_stack16(0x48, 0x48, 0x58)]]
void service(x86_owned_cpl3_interrupt32_state_t *state) {
  state->eax ^= 1;
}

// CHECK-LABEL: service:
// CHECK: lssl %ss:(%esi), %esp
// CHECK-NEXT: popal
// CHECK-NEXT: iretl
