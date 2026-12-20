// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -Oz -ffreestanding -fno-unwind-tables -fno-asynchronous-unwind-tables -mllvm -enable-machine-outliner=always -mllvm -x86-ia16-outline-epilogues -mllvm -verify-machineinstrs -c %s -o %t.o
// RUN: llvm-objdump -dr --triple=ia16-none-elf %t.o | FileCheck %s

#include "../../../../llvm/utils/ia16/size-sharing-runtime/islands.c"
#include "../../../../llvm/utils/ia16/size-sharing-runtime/prologues.c"
#include "../../../../llvm/utils/ia16/size-sharing-runtime/farcall.c"

// The same ordinary error block is reached by short branches through the
// first relaxed conditional's long JMP.
// CHECK-LABEL: <many_exits>:
// CHECK: je
// CHECK-NEXT: [[ISLAND:[0-9a-f]+]]: {{.*}} jmp
// CHECK: jne 0x[[ISLAND]]
// CHECK: jne 0x[[ISLAND]]

// All ten repeated prologues call one checked same-segment helper.
// CHECK-LABEL: <f1>:
// CHECK-NEXT: {{.*}}callw
// CHECK-NEXT: {{.*}} R_386_IA16_PCREL16_CHECKED [[PROLOGUE:OUTLINED_FUNCTION_[0-9]+]]
// CHECK-LABEL: <f2>:
// CHECK-NEXT: {{.*}}callw
// CHECK-NEXT: {{.*}} R_386_IA16_PCREL16_CHECKED [[PROLOGUE]]

// Register-image far calls and pushed-word INTs share their own helpers.
// CHECK-LABEL: <w1>:
// CHECK: callw {{.*}}<__ia16_firmware_frame>
// CHECK-LABEL: <w2>:
// CHECK: callw {{.*}}<__ia16_firmware_frame>
// CHECK-LABEL: <w3>:
// CHECK: callw {{.*}}<__ia16_firmware_frame>
// CHECK-LABEL: <p1>:
// CHECK: callw {{.*}}<__ia16_firmware_frame.1>
// CHECK-LABEL: <p2>:
// CHECK: callw {{.*}}<__ia16_firmware_frame.1>
// CHECK-LABEL: <p3>:
// CHECK: callw {{.*}}<__ia16_firmware_frame.1>
// CHECK-LABEL: <c1>:
// CHECK: callw {{.*}}<__ia16_firmware_frame.2>
// CHECK-LABEL: <c2>:
// CHECK: callw {{.*}}<__ia16_firmware_frame.2>
// CHECK-LABEL: <c3>:
// CHECK: callw {{.*}}<__ia16_firmware_frame.2>
// CHECK-LABEL: <s1>:
// CHECK: callw {{.*}}<__ia16_firmware_frame.3>
// CHECK-LABEL: <s2>:
// CHECK: callw {{.*}}<__ia16_firmware_frame.3>
// CHECK-LABEL: <__ia16_firmware_frame>:
// CHECK: lretw
// CHECK-LABEL: <__ia16_firmware_frame.1>:
// CHECK: int
// CHECK-LABEL: <__ia16_firmware_frame.2>:
// CHECK: pushfw
// CHECK: lretw
// CHECK: popfw
// CHECK-LABEL: <__ia16_firmware_frame.3>:
// CHECK: pushfw
// CHECK: lretw
// CHECK: popfw
// CHECK: <[[PROLOGUE]]>:
// CHECK: xchgw %bx, 0x2(%bp)
// CHECK: xchgw %bx, (%bp)
// CHECK: xchgw %bx, -0x2(%bp)
// CHECK: retw
